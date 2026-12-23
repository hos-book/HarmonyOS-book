#include "hsda_core.h"
#include "speech_stream.h"
#include "comic_translation.h"
#include <napi/native_api.h>
#include <algorithm>
#include <chrono>
#include <condition_variable>
#include <cstring>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>
#include <unistd.h>
#include <zlib.h>

namespace {
void Check(bool success, const char *message = "rust_core_input") {
    if (!success) throw std::runtime_error(message);
}

void Status(uint32_t status) {
    if (status == 1) throw std::runtime_error("import_mobi_invalid");
    if (status == 2) throw std::runtime_error("import_mobi_size");
    if (status == 3) throw std::runtime_error("offline_tts_audio");
    if (status == 5) throw std::runtime_error("EPUB 元数据或目录过大");
    if (status == 6) throw std::runtime_error("EPUB XML 结构过大");
    if (status == 7) throw std::runtime_error("HTML 编解码超时");
    if (status == 8) throw std::runtime_error("TXT_CHAPTER_TOO_LARGE");
    if (status == 9) throw std::runtime_error("continuation_package_failed");
    Check(status == 0);
}

std::vector<napi_value> Args(napi_env env, napi_callback_info info, size_t count) {
    std::vector<napi_value> args(count);
    size_t received = count;
    Check(napi_get_cb_info(env, info, &received, args.data(), nullptr, nullptr) == napi_ok && received == count);
    return args;
}

uint32_t Uint(napi_env env, napi_value value) {
    double number;
    Check(napi_get_value_double(env, value, &number) == napi_ok && number >= 0 &&
        number <= UINT32_MAX && number == static_cast<uint32_t>(number));
    return static_cast<uint32_t>(number);
}

std::u16string Text(napi_env env, napi_value value) {
    size_t length = 0;
    Check(napi_get_value_string_utf16(env, value, nullptr, 0, &length) == napi_ok);
    std::u16string text(length + 1, u'\0');
    Check(napi_get_value_string_utf16(env, value, text.data(), text.size(), &length) == napi_ok);
    text.resize(length);
    return text;
}

struct TypedData { void *data; size_t length; };
TypedData Typed(napi_env env, napi_value value, napi_typedarray_type expected) {
    napi_typedarray_type type;
    napi_value buffer;
    TypedData result {};
    size_t offset = 0;
    Check(napi_get_typedarray_info(env, value, &type, &result.length, &result.data, &buffer, &offset) == napi_ok &&
        type == expected);
    return result;
}

napi_value TextResult(napi_env env, HsdaBuffer<uint16_t> buffer) {
    // Rust text buffers include a terminator after their logical length.
    napi_value result = nullptr;
    napi_status status = napi_create_string_utf16(env, reinterpret_cast<const char16_t *>(buffer.data), buffer.len, &result);
    hsda_text_free(buffer);
    Check(status == napi_ok, "rust_core_output");
    return result;
}

napi_value Bytes(napi_env env, const void *data, size_t length, bool typed = true) {
    napi_value buffer, result;
    void *destination = nullptr;
    Check(napi_create_arraybuffer(env, length, &destination, &buffer) == napi_ok, "rust_core_output");
    if (length) std::memcpy(destination, data, length);
    if (!typed) return buffer;
    Check(napi_create_typedarray(env, napi_uint8_array, length, buffer, 0, &result) == napi_ok, "rust_core_output");
    return result;
}

template<typename F> napi_value Call(napi_env env, F operation) {
    try { return operation(); }
    catch (const std::exception &error) { napi_throw_error(env, nullptr, error.what()); return nullptr; }
}

struct RuleHostWakeup {
    std::mutex mutex;
    std::condition_variable changed;
};

RuleHostWakeup &HostWakeup() {
    static RuleHostWakeup wakeup;
    return wakeup;
}

napi_value WaitRuleHostReply(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto control = Typed(env, args[0], napi_int32_array);
        const auto timeout = std::chrono::milliseconds(Uint(env, args[1]));
        auto *state = static_cast<int32_t *>(control.data);
        auto &wakeup = HostWakeup();
        {
            std::unique_lock<std::mutex> lock(wakeup.mutex);
            // The shared flags identify this task while the condition variable carries wakeups.
            wakeup.changed.wait_for(lock, timeout, [state]() {
                return __atomic_load_n(state, __ATOMIC_ACQUIRE) != 0 ||
                    __atomic_load_n(state + 1, __ATOMIC_ACQUIRE) != 0;
            });
        }
        napi_value result;
        napi_get_undefined(env, &result);
        return result;
    });
}

napi_value NotifyRuleHostReply(napi_env env, napi_callback_info) {
    return Call(env, [&]() {
        auto &wakeup = HostWakeup();
        // Serialize notification with the predicate check and entry into the wait.
        {
            std::lock_guard<std::mutex> lock(wakeup.mutex);
            wakeup.changed.notify_all();
        }
        napi_value result;
        napi_get_undefined(env, &result);
        return result;
    });
}

napi_value ContinuationTransfer(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        auto input = Text(env, args[0]);
        auto output = hsda_continuation_transfer(reinterpret_cast<const uint16_t *>(input.data()), input.size());
        Status(output.status);
        return TextResult(env, output);
    });
}

napi_value Transform(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto input = Text(env, args[0]);
        auto result = hsda_text(reinterpret_cast<const uint16_t *>(input.data()), input.size(), Uint(env, args[1]));
        Status(result.status);
        return TextResult(env, result);
    });
}

napi_value EpubBody(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto text = Text(env, args[0]), prefix = Text(env, args[1]);
        uint32_t count = 0;
        Check(napi_get_array_length(env, args[2], &count) == napi_ok);
        std::vector<std::u16string> images;
        images.reserve(count);
        for (uint32_t index = 0; index < count; ++index) {
            napi_value image;
            Check(napi_get_element(env, args[2], index, &image) == napi_ok);
            images.push_back(Text(env, image));
        }
        std::vector<HsdaInputText> input;
        input.reserve(count);
        for (const auto &image : images) {
            input.push_back({reinterpret_cast<const uint16_t *>(image.data()), image.size()});
        }
        return TextResult(env, hsda_epub_body(reinterpret_cast<const uint16_t *>(text.data()), text.size(),
            reinterpret_cast<const uint16_t *>(prefix.data()), prefix.size(), input.data(), input.size()));
    });
}

napi_value BoundedHtml(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto input = Text(env, args[0]);
        bool encode = false;
        Check(napi_get_value_bool(env, args[1], &encode) == napi_ok);
        auto buffer = hsda_html_bounded(reinterpret_cast<const uint16_t *>(input.data()), input.size(),
            encode, Uint(env, args[2]));
        Status(buffer.status);
        return TextResult(env, buffer);
    });
}

napi_value CleanBatch(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        uint32_t length = 0;
        Check(napi_get_array_length(env, args[0], &length) == napi_ok);
        napi_value output;
        Check(napi_create_array_with_length(env, length, &output) == napi_ok, "rust_core_output");
        for (uint32_t index = 0; index < length; ++index) {
            napi_value value;
            Check(napi_get_element(env, args[0], index, &value) == napi_ok);
            auto input = Text(env, value);
            auto buffer = hsda_text(reinterpret_cast<const uint16_t *>(input.data()), input.size(), 0);
            Check(napi_set_element(env, output, index, TextResult(env, buffer)) == napi_ok, "rust_core_output");
        }
        return output;
    });
}

napi_value Search(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto text = Text(env, args[0]), keyword = Text(env, args[1]);
        auto offsets = hsda_search(reinterpret_cast<const uint16_t *>(text.data()), text.size(),
            reinterpret_cast<const uint16_t *>(keyword.data()), keyword.size(), Uint(env, args[2]));
        napi_value buffer = nullptr, result = nullptr;
        void *data = nullptr;
        napi_status status = napi_create_arraybuffer(env, offsets.len * sizeof(uint32_t), &data, &buffer);
        if (status == napi_ok) {
            if (offsets.len) std::memcpy(data, offsets.data, offsets.len * sizeof(uint32_t));
            status = napi_create_typedarray(env, napi_uint32_array, offsets.len, buffer, 0, &result);
        }
        hsda_offsets_free(offsets);
        Check(status == napi_ok, "rust_core_output");
        return result;
    });
}

napi_value WhiteBorder(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto pixels = Typed(env, args[0], napi_uint8_array);
        double crop[4];
        hsda_white_border(static_cast<const uint8_t *>(pixels.data), pixels.length,
            Uint(env, args[1]), Uint(env, args[2]), crop);
        napi_value output;
        Check(napi_create_array_with_length(env, 4, &output) == napi_ok, "rust_core_output");
        for (uint32_t index = 0; index < 4; ++index) {
            napi_value number;
            Check(napi_create_double(env, crop[index], &number) == napi_ok &&
                napi_set_element(env, output, index, number) == napi_ok, "rust_core_output");
        }
        return output;
    });
}

template<typename Run>
napi_value TextBatch(napi_env env, napi_callback_info info, size_t argc, Run run) {
    return Call(env, [&]() {
        auto args = Args(env, info, argc);
        uint32_t count = 0;
        Check(napi_get_array_length(env, args[0], &count) == napi_ok);
        std::vector<std::u16string> texts;
        texts.reserve(count);
        std::vector<HsdaInputText> input;
        input.reserve(count);
        for (uint32_t index = 0; index < count; ++index) {
            napi_value value;
            Check(napi_get_element(env, args[0], index, &value) == napi_ok);
            texts.push_back(Text(env, value));
            input.push_back({reinterpret_cast<const uint16_t *>(texts.back().data()), texts.back().size()});
        }
        return run(input, args);
    });
}

napi_value PackedOffsets(napi_env env, HsdaBuffer<uint32_t> offsets) {
    napi_value result;
    try { result = Bytes(env, offsets.data, offsets.len * sizeof(uint32_t), false); }
    catch (...) { hsda_offsets_free(offsets); throw; }
    hsda_offsets_free(offsets);
    return result;
}

napi_value SearchBatch(napi_env env, napi_callback_info info) {
    return TextBatch(env, info, 3, [env](const auto &input, const auto &args) {
        auto keyword = Text(env, args[1]);
        return PackedOffsets(env, hsda_search_batch(input.data(), input.size(),
            reinterpret_cast<const uint16_t *>(keyword.data()), keyword.size(), Uint(env, args[2])));
    });
}

napi_value ComicImageRows(napi_env env, napi_callback_info info) {
    return TextBatch(env, info, 2, [env](const auto &input, const auto &args) {
        auto flags = Typed(env, args[1], napi_uint8_array);
        Check(flags.length == input.size());
        return PackedOffsets(env, hsda_comic_images(input.data(), input.size(), static_cast<const uint8_t *>(flags.data)));
    });
}

napi_value ComicImageTiles(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto width = Uint(env, args[0]);
        Check(width > 0);
        return PackedOffsets(env, hsda_comic_image_tiles(width, Uint(env, args[1]), Uint(env, args[2])));
    });
}

napi_value Wave(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto samples = Typed(env, args[0], napi_float32_array);
        auto buffer = hsda_wave(static_cast<const float *>(samples.data), samples.length, Uint(env, args[1]));
        Status(buffer.status);
        napi_value output;
        try { output = Bytes(env, buffer.data, buffer.len, false); }
        catch (...) { hsda_bytes_free(buffer); throw; }
        hsda_bytes_free(buffer);
        return output;
    });
}

struct EpubZipJob {
    int destination = -1;
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    int fd = -1;
    size_t fileSize = 0;
    std::vector<uint32_t> entries;
    std::vector<std::vector<uint8_t>> output;
    std::string error;
    ~EpubZipJob() {
        if (fd >= 0) close(fd);
        if (destination >= 0) close(destination);
    }
};

std::vector<uint8_t> ReadEpubBytes(const EpubZipJob &job, size_t offset, size_t length) {
    if (offset > job.fileSize || length > 64 * 1024 * 1024 || length > job.fileSize - offset) {
        throw std::runtime_error("EPUB ZIP 读取范围超出文件: offset=" + std::to_string(offset) +
            "; length=" + std::to_string(length) + "; fileSize=" + std::to_string(job.fileSize));
    }
    std::vector<uint8_t> bytes(length);
    size_t at = 0;
    while (at < length) {
        ssize_t count = pread(job.fd, bytes.data() + at, length - at, static_cast<off_t>(offset + at));
        Check(count > 0, "EPUB 压缩包数据缺失");
        at += static_cast<size_t>(count);
    }
    return bytes;
}

void StreamZipEntry(const EpubZipJob &job, size_t offset, size_t compressed, size_t size, uint32_t method) {
    constexpr size_t chunk = 256 * 1024;
    auto append = [&](const uint8_t *bytes, size_t length) {
        Check(length <= size, "zip_size");
        size -= length;
        while (length > 0) {
            ssize_t count = write(job.destination, bytes, length);
            Check(count > 0, "zip_write");
            bytes += count;
            length -= count;
        }
    };
    Check(method == 0 || method == 8, "zip_method");
    std::vector<uint8_t> output(chunk);
    z_stream stream {};
    if (method == 8) Check(inflateInit2(&stream, -15) == Z_OK, "zip_init");
    auto end = std::unique_ptr<z_stream, decltype(&inflateEnd)>(method == 8 ? &stream : nullptr, inflateEnd);
    int status = Z_OK;
    while (compressed > 0) {
        auto input = ReadEpubBytes(job, offset, std::min(chunk, compressed));
        offset += input.size();
        compressed -= input.size();
        if (method == 0) {
            append(input.data(), input.size());
            continue;
        }
        stream.next_in = input.data();
        stream.avail_in = input.size();
        do {
            stream.next_out = output.data();
            stream.avail_out = output.size();
            status = inflate(&stream, Z_NO_FLUSH);
            Check(status == Z_OK || status == Z_STREAM_END, "zip_inflate");
            append(output.data(), output.size() - stream.avail_out);
        } while (status != Z_STREAM_END && (stream.avail_in || (!compressed && !stream.avail_out)));
        if (status == Z_STREAM_END) break;
    }
    Check(size == 0 && (method == 0 || status == Z_STREAM_END), "zip_entry");
}

void ExecuteEpubZip(napi_env, void *data) {
    auto &job = *static_cast<EpubZipJob *>(data);
    try {
        job.output.reserve(job.entries.size() / 4);
        for (size_t index = 0; index < job.entries.size(); index += 4) {
            size_t offset = static_cast<size_t>(job.entries[index]);
            size_t compressed = static_cast<size_t>(job.entries[index + 1]);
            size_t size = static_cast<size_t>(job.entries[index + 2]);
            uint32_t method = static_cast<uint32_t>(job.entries[index + 3]);
            auto header = ReadEpubBytes(job, offset, 30);
            const auto word = [&](size_t at) -> uint32_t {
                return header[at] | (static_cast<uint32_t>(header[at + 1]) << 8);
            };
            Check(word(0) == 0x4b50 && word(2) == 0x0403 && word(8) == method &&
                (word(6) & 1) == 0, "EPUB 资源头损坏");
            offset += 30 + word(26) + word(28);
            if (job.destination >= 0) {
                StreamZipEntry(job, offset, compressed, size, method);
                continue;
            }
            auto input = ReadEpubBytes(job, offset, compressed);
            if (method == 0) {
                job.output.push_back(std::move(input));
            } else if (method == 8) {
                std::vector<uint8_t> output(std::max<size_t>(1, size));
                z_stream stream {};
                Check(inflateInit2(&stream, -15) == Z_OK, "EPUB 解压初始化失败");
                stream.next_in = input.data();
                stream.avail_in = static_cast<uInt>(input.size());
                stream.next_out = output.data();
                stream.avail_out = static_cast<uInt>(output.size());
                int status = inflate(&stream, Z_FINISH);
                size_t expanded = stream.total_out;
                inflateEnd(&stream);
                Check(status == Z_STREAM_END && expanded == size, "EPUB 资源解压失败");
                output.resize(size);
                job.output.push_back(std::move(output));
            } else {
                throw std::runtime_error("EPUB 压缩方式超出支持范围");
            }
        }
    } catch (const std::exception &error) { job.error = error.what(); }
}

void FinalizeEpubBytes(napi_env, void *, void *hint) {
    delete static_cast<std::vector<uint8_t> *>(hint);
}

napi_value EpubBytes(napi_env env, std::vector<uint8_t> &bytes) {
    if (bytes.empty()) return Bytes(env, nullptr, 0, false);
    auto owned = std::make_unique<std::vector<uint8_t>>(std::move(bytes));
    napi_value result;
    Check(napi_create_external_arraybuffer(env, owned->data(), owned->size(), FinalizeEpubBytes,
        owned.get(), &result) == napi_ok, "rust_core_output");
    // The ArrayBuffer now owns the decoded entry through its finalizer.
    owned.release();
    return result;
}

void CompleteEpubZip(napi_env env, napi_status status, void *data) {
    std::unique_ptr<EpubZipJob> job(static_cast<EpubZipJob *>(data));
    if (status != napi_ok) job->error = "epub_zip_worker";
    napi_value output = nullptr;
    if (job->error.empty()) {
        try {
            Check(napi_create_array_with_length(env, job->output.size(), &output) == napi_ok, "rust_core_output");
            for (uint32_t index = 0; index < job->output.size(); ++index) {
                Check(napi_set_element(env, output, index, EpubBytes(env, job->output[index])) == napi_ok,
                    "rust_core_output");
            }
        } catch (const std::exception &error) { job->error = error.what(); }
    }
    if (job->error.empty()) { napi_resolve_deferred(env, job->deferred, output); }
    else {
        napi_value message, error;
        napi_create_string_utf8(env, job->error.c_str(), NAPI_AUTO_LENGTH, &message);
        napi_create_error(env, nullptr, message, &error);
        napi_reject_deferred(env, job->deferred, error);
    }
    napi_delete_async_work(env, job->work);
}

template<bool extract>
napi_value ReadEpubEntries(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, extract ? 4 : 3);
        auto job = std::make_unique<EpubZipJob>();
        if (extract) {
            job->destination = dup(static_cast<int>(Uint(env, args[3])));
            Check(job->destination >= 0, "zip_destination");
        }
        job->fd = dup(static_cast<int>(Uint(env, args[0])));
        Check(job->fd >= 0, "EPUB 文件打开失败");
        job->fileSize = Uint(env, args[1]);
        uint32_t length = 0;
        Check(napi_get_array_length(env, args[2], &length) == napi_ok && length % 4 == 0);
        job->entries.reserve(length);
        for (uint32_t index = 0; index < length; ++index) {
            napi_value value;
            Check(napi_get_element(env, args[2], index, &value) == napi_ok);
            job->entries.push_back(Uint(env, value));
        }
        napi_value name, promise;
        try {
            Check(napi_create_promise(env, &job->deferred, &promise) == napi_ok &&
                napi_create_string_utf8(env, "EpubZipRead", NAPI_AUTO_LENGTH, &name) == napi_ok &&
                napi_create_async_work(env, nullptr, name, ExecuteEpubZip, CompleteEpubZip, job.get(), &job->work) == napi_ok &&
                napi_queue_async_work(env, job->work) == napi_ok, "epub_zip_worker");
        } catch (...) {
            if (job->work) napi_delete_async_work(env, job->work);
            throw;
        }
        job.release();
        return promise;
    });
}

struct HuffHandle {
    void *decoder = nullptr;
    ~HuffHandle() { hsda_huff_release(decoder); }
};

void FinalizeHuff(napi_env, void *data, void *) { delete static_cast<HuffHandle *>(data); }

struct MobiJob {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    napi_ref handleRef = nullptr;
    std::vector<std::vector<uint8_t>> input;
    std::vector<HsdaBuffer<uint8_t>> output;
    HuffHandle *huff = nullptr;
    void *createdDecoder = nullptr;
    size_t capacity = 0;
    bool create = false;
    bool kf8 = false;
    HsdaBuffer<HsdaBuffer<uint8_t>> sections {};
    std::string error;
    ~MobiJob() {
        for (auto bytes : output) hsda_bytes_free(bytes);
        hsda_huff_release(createdDecoder);
        hsda_sections_free(sections);
    }
};

std::vector<std::vector<uint8_t>> Records(napi_env env, napi_value array) {
    uint32_t length = 0;
    Check(napi_get_array_length(env, array, &length) == napi_ok);
    std::vector<std::vector<uint8_t>> records;
    records.reserve(length);
    for (uint32_t index = 0; index < length; ++index) {
        napi_value value;
        Check(napi_get_element(env, array, index, &value) == napi_ok);
        auto bytes = Typed(env, value, napi_uint8_array);
        records.emplace_back(bytes.length);
        if (bytes.length) std::memcpy(records.back().data(), bytes.data, bytes.length);
    }
    return records;
}

void ExecuteMobi(napi_env, void *data) {
    auto &job = *static_cast<MobiJob *>(data);
    try {
        if (job.kf8) {
            std::vector<HsdaInputBytes> records;
            for (size_t index = 1; index < job.input.size(); ++index) {
                const auto &input = job.input[index];
                records.push_back({input.data(), input.size()});
            }
            const auto &raw = job.input[0];
            job.sections = hsda_kf8(raw.data(), raw.size(), records.data(), records.size(), job.capacity);
            Status(job.sections.status);
        } else if (job.create) {
            std::vector<HsdaInputBytes> records;
            for (const auto &input : job.input) records.push_back({input.data(), input.size()});
            uint32_t status = 0;
            job.createdDecoder = hsda_huff_create(records.data(), records.size(), job.capacity, &status);
            Status(status);
        } else {
            job.output.reserve(job.input.size());
            for (const auto &input : job.input) {
                auto output = job.huff ? hsda_huff_unpack(job.huff->decoder, input.data(), input.size()) :
                    hsda_palmdoc(input.data(), input.size(), job.capacity);
                job.output.push_back(output);
                Status(output.status);
            }
        }
    } catch (const std::exception &error) { job.error = error.what(); }
}

void CompleteMobi(napi_env env, napi_status status, void *data) {
    std::unique_ptr<MobiJob> job(static_cast<MobiJob *>(data));
    if (status != napi_ok) job->error = "rust_core_worker";
    napi_value output = nullptr;
    if (job->error.empty()) {
        try {
            if (job->create) {
                auto handle = std::make_unique<HuffHandle>();
                handle->decoder = job->createdDecoder;
                job->createdDecoder = nullptr;
                Check(napi_create_external(env, handle.get(), FinalizeHuff, nullptr, &output) == napi_ok, "rust_core_output");
                handle.release();
            } else {
                const size_t count = job->kf8 ? job->sections.len : job->output.size();
                Check(napi_create_array_with_length(env, count, &output) == napi_ok, "rust_core_output");
                for (uint32_t index = 0; index < count; ++index) {
                    const auto &bytes = job->kf8 ? job->sections.data[index] : job->output[index];
                    Check(napi_set_element(env, output, index, Bytes(env, bytes.data, bytes.len)) == napi_ok, "rust_core_output");
                }
            }
        } catch (const std::exception &error) { job->error = error.what(); }
    }
    if (job->error.empty()) { napi_resolve_deferred(env, job->deferred, output); }
    else {
        napi_value message, error;
        napi_create_string_utf8(env, job->error.c_str(), NAPI_AUTO_LENGTH, &message);
        napi_create_error(env, nullptr, message, &error);
        napi_reject_deferred(env, job->deferred, error);
    }
    if (job->handleRef) napi_delete_reference(env, job->handleRef);
    napi_delete_async_work(env, job->work);
}

napi_value QueueMobi(napi_env env, std::unique_ptr<MobiJob> job) {
    napi_value name, promise;
    try {
        Check(napi_create_promise(env, &job->deferred, &promise) == napi_ok &&
            napi_create_string_utf8(env, "RustMobi", NAPI_AUTO_LENGTH, &name) == napi_ok &&
            napi_create_async_work(env, nullptr, name, ExecuteMobi, CompleteMobi, job.get(), &job->work) == napi_ok &&
            napi_queue_async_work(env, job->work) == napi_ok, "rust_core_worker");
    } catch (...) {
        if (job->handleRef) napi_delete_reference(env, job->handleRef);
        if (job->work) napi_delete_async_work(env, job->work);
        throw;
    }
    job.release();
    return promise;
}

napi_value CreateHuff(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto job = std::make_unique<MobiJob>();
        job->create = true;
        job->capacity = Uint(env, args[1]);
        job->input = Records(env, args[0]);
        return QueueMobi(env, std::move(job));
    });
}

napi_value DecodeMobi(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto job = std::make_unique<MobiJob>();
        job->capacity = Uint(env, args[1]);
        job->input = Records(env, args[0]);
        napi_valuetype type;
        Check(napi_typeof(env, args[2], &type) == napi_ok);
        if (type != napi_undefined) {
            Check(napi_get_value_external(env, args[2], reinterpret_cast<void **>(&job->huff)) == napi_ok &&
                job->huff->decoder, "import_mobi_invalid");
            Check(napi_create_reference(env, args[2], 1, &job->handleRef) == napi_ok, "rust_core_worker");
        }
        return QueueMobi(env, std::move(job));
    });
}

napi_value ReleaseHuff(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        HuffHandle *handle = nullptr;
        Check(napi_get_value_external(env, args[0], reinterpret_cast<void **>(&handle)) == napi_ok);
        hsda_huff_release(handle->decoder);
        handle->decoder = nullptr;
        napi_value result;
        napi_get_undefined(env, &result);
        return result;
    });
}

napi_value RebuildKf8(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto job = std::make_unique<MobiJob>();
        job->kf8 = true;
        job->input = Records(env, args[0]);
        auto fragments = Records(env, args[1]);
        job->capacity = job->input.size();
        for (auto &record : fragments) job->input.push_back(std::move(record));
        auto raw = Typed(env, args[2], napi_uint8_array);
        std::vector<uint8_t> body(raw.length);
        if (raw.length) std::memcpy(body.data(), raw.data, raw.length);
        job->input.insert(job->input.begin(), std::move(body));
        return QueueMobi(env, std::move(job));
    });
}

struct TxtHandle {
    void *parser = nullptr;
    ~TxtHandle() { hsda_txt_release(parser); }
};

void FinalizeTxt(napi_env, void *data, void *) { delete static_cast<TxtHandle *>(data); }

struct TxtJob {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    napi_ref handleRef = nullptr;
    TxtHandle *handle = nullptr;
    std::u16string input;
    bool finalChunk = false;
    HsdaBuffer<HsdaTxtSection> sections {};
    std::string error;
    ~TxtJob() { hsda_txt_sections_free(sections); }
};

napi_value TxtText(napi_env env, const HsdaBuffer<uint16_t> &buffer) {
    napi_value result = nullptr;
    Check(napi_create_string_utf16(env, reinterpret_cast<const char16_t *>(buffer.data), buffer.len, &result) == napi_ok,
        "rust_core_output");
    return result;
}

struct RankingJob {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    std::u16string input[4];
    bool cached = false;
    double now = 0;
    HsdaRankingResult result {};
    std::string error;
    ~RankingJob() { hsda_ranking_free(result); }
};

void ExecuteRanking(napi_env, void *data) {
    auto &job = *static_cast<RankingJob *>(data);
    HsdaInputText input[4];
    for (size_t index = 0; index < 4; ++index) {
        input[index] = {reinterpret_cast<const uint16_t *>(job.input[index].data()), job.input[index].size()};
    }
    try {
        job.result = hsda_ranking(input, job.cached, job.now);
        Check(job.result.books.status == 0, "ranking_parse");
    } catch (const std::exception &error) { job.error = error.what(); }
}

void RankingNumber(napi_env env, napi_value item, const char *name, double number) {
    napi_value value;
    Check(napi_create_double(env, number, &value) == napi_ok &&
        napi_set_named_property(env, item, name, value) == napi_ok, "rust_core_output");
}

void CompleteRanking(napi_env env, napi_status status, void *data) {
    std::unique_ptr<RankingJob> job(static_cast<RankingJob *>(data));
    if (status != napi_ok) job->error = "rust_core_worker";
    napi_value output = nullptr;
    if (job->error.empty()) {
        try {
            napi_value books;
            Check(napi_create_object(env, &output) == napi_ok &&
                napi_create_array_with_length(env, job->result.books.len, &books) == napi_ok, "rust_core_output");
            const char *names[] = {"id", "platformId", "title", "author", "narrator", "coverUrl", "originalUrl", "intro"};
            for (uint32_t index = 0; index < job->result.books.len; ++index) {
                const auto &book = job->result.books.data[index];
                napi_value item;
                Check(napi_create_object(env, &item) == napi_ok, "rust_core_output");
                for (size_t field = 0; field < 8; ++field) {
                    Check(napi_set_named_property(env, item, names[field], TxtText(env, book.fields[field])) == napi_ok,
                        "rust_core_output");
                }
                RankingNumber(env, item, "rank", book.rank);
                RankingNumber(env, item, "rating", book.rating);
                RankingNumber(env, item, "contentType", book.contentType);
                Check(napi_set_element(env, books, index, item) == napi_ok, "rust_core_output");
            }
            Check(napi_set_named_property(env, output, "books", books) == napi_ok, "rust_core_output");
            RankingNumber(env, output, "fetchedAt", job->result.fetchedAt);
            Check(napi_set_named_property(env, output, "dataDate", TxtText(env, job->result.dataDate)) == napi_ok,
                "rust_core_output");
        } catch (const std::exception &error) { job->error = error.what(); }
    }
    if (job->error.empty()) { napi_resolve_deferred(env, job->deferred, output); }
    else {
        napi_value message, error;
        napi_create_string_utf8(env, job->error.c_str(), NAPI_AUTO_LENGTH, &message);
        napi_create_error(env, nullptr, message, &error);
        napi_reject_deferred(env, job->deferred, error);
    }
    napi_delete_async_work(env, job->work);
}

napi_value ParseRanking(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 6);
        auto job = std::make_unique<RankingJob>();
        for (size_t index = 0; index < 4; ++index) job->input[index] = Text(env, args[index]);
        Check(napi_get_value_bool(env, args[4], &job->cached) == napi_ok &&
            napi_get_value_double(env, args[5], &job->now) == napi_ok);
        napi_value name, promise;
        try {
            Check(napi_create_promise(env, &job->deferred, &promise) == napi_ok &&
                napi_create_string_utf8(env, "RustRankingParse", NAPI_AUTO_LENGTH, &name) == napi_ok &&
                napi_create_async_work(env, nullptr, name, ExecuteRanking, CompleteRanking, job.get(), &job->work) == napi_ok &&
                napi_queue_async_work(env, job->work) == napi_ok, "rust_core_worker");
        } catch (...) {
            if (job->work) napi_delete_async_work(env, job->work);
            throw;
        }
        job.release();
        return promise;
    });
}

void ExecuteTxt(napi_env, void *data) {
    auto &job = *static_cast<TxtJob *>(data);
    try {
        job.sections = hsda_txt_feed(job.handle->parser,
            reinterpret_cast<const uint16_t *>(job.input.data()), job.input.size(), job.finalChunk);
        Status(job.sections.status);
    } catch (const std::exception &error) { job.error = error.what(); }
}

void CompleteTxt(napi_env env, napi_status status, void *data) {
    std::unique_ptr<TxtJob> job(static_cast<TxtJob *>(data));
    if (status != napi_ok) job->error = "rust_core_worker";
    napi_value output = nullptr;
    if (job->error.empty()) {
        try {
            Check(napi_create_array_with_length(env, job->sections.len, &output) == napi_ok, "rust_core_output");
            for (uint32_t index = 0; index < job->sections.len; ++index) {
                const auto &section = job->sections.data[index];
                napi_value item, preserve;
                Check(napi_create_object(env, &item) == napi_ok &&
                    napi_get_boolean(env, section.preserveChapter, &preserve) == napi_ok, "rust_core_output");
                Check(napi_set_named_property(env, item, "title", TxtText(env, section.title)) == napi_ok &&
                    napi_set_named_property(env, item, "content", TxtText(env, section.content)) == napi_ok &&
                    napi_set_named_property(env, item, "preserveChapter", preserve) == napi_ok &&
                    napi_set_element(env, output, index, item) == napi_ok, "rust_core_output");
            }
        } catch (const std::exception &error) { job->error = error.what(); }
    }
    if (job->error.empty()) { napi_resolve_deferred(env, job->deferred, output); }
    else {
        napi_value message, error;
        napi_create_string_utf8(env, job->error.c_str(), NAPI_AUTO_LENGTH, &message);
        napi_create_error(env, nullptr, message, &error);
        napi_reject_deferred(env, job->deferred, error);
    }
    napi_delete_reference(env, job->handleRef);
    napi_delete_async_work(env, job->work);
}

napi_value CreateTxt(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        auto title = Text(env, args[0]);
        auto handle = std::make_unique<TxtHandle>();
        handle->parser = hsda_txt_create(reinterpret_cast<const uint16_t *>(title.data()), title.size());
        napi_value output;
        Check(napi_create_external(env, handle.get(), FinalizeTxt, nullptr, &output) == napi_ok, "rust_core_output");
        handle.release();
        return output;
    });
}

napi_value FeedTxt(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto job = std::make_unique<TxtJob>();
        Check(napi_get_value_external(env, args[0], reinterpret_cast<void **>(&job->handle)) == napi_ok);
        job->input = Text(env, args[1]);
        Check(napi_get_value_bool(env, args[2], &job->finalChunk) == napi_ok);
        napi_value name, promise;
        try {
            Check(napi_create_reference(env, args[0], 1, &job->handleRef) == napi_ok &&
                napi_create_promise(env, &job->deferred, &promise) == napi_ok &&
                napi_create_string_utf8(env, "RustTxtImport", NAPI_AUTO_LENGTH, &name) == napi_ok &&
                napi_create_async_work(env, nullptr, name, ExecuteTxt, CompleteTxt, job.get(), &job->work) == napi_ok &&
                napi_queue_async_work(env, job->work) == napi_ok, "rust_core_worker");
        } catch (...) {
            if (job->handleRef) napi_delete_reference(env, job->handleRef);
            if (job->work) napi_delete_async_work(env, job->work);
            throw;
        }
        job.release();
        return promise;
    });
}

napi_value ReleaseTxt(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        TxtHandle *handle = nullptr;
        Check(napi_get_value_external(env, args[0], reinterpret_cast<void **>(&handle)) == napi_ok);
        hsda_txt_release(handle->parser);
        handle->parser = nullptr;
        napi_value result;
        napi_get_undefined(env, &result);
        return result;
    });
}

template<typename T> struct RustOwned {
    T value;
    void (*release)(T);
    ~RustOwned() { release(value); }
};

napi_value DialogueOffsets(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto text = Text(env, args[0]), pairs = Text(env, args[1]);
        RustOwned<HsdaBuffer<uint32_t>> result {hsda_dialogue_offsets(
            reinterpret_cast<const uint16_t *>(text.data()), text.size(),
            reinterpret_cast<const uint16_t *>(pairs.data()), pairs.size()), hsda_offsets_free};
        return Bytes(env, result.value.data, result.value.len * sizeof(uint32_t), false);
    });
}

napi_value Property(napi_env env, napi_value object, const char *name) {
    napi_value value;
    Check(napi_get_named_property(env, object, name, &value) == napi_ok);
    return value;
}

napi_value Element(napi_env env, napi_value array, uint32_t index) {
    napi_value value;
    Check(napi_get_element(env, array, index, &value) == napi_ok);
    return value;
}

uint32_t Length(napi_env env, napi_value array) {
    uint32_t length;
    Check(napi_get_array_length(env, array, &length) == napi_ok);
    return length;
}

double Number(napi_env env, napi_value value) {
    double number;
    Check(napi_get_value_double(env, value, &number) == napi_ok);
    return number;
}

bool Boolean(napi_env env, napi_value value) {
    bool result;
    Check(napi_get_value_bool(env, value, &result) == napi_ok);
    return result;
}

void Set(napi_env env, napi_value object, const char *name, napi_value value) {
    Check(napi_set_named_property(env, object, name, value) == napi_ok, "rust_core_output");
}

void SetNumber(napi_env env, napi_value object, const char *name, double number) {
    napi_value value;
    Check(napi_create_double(env, number, &value) == napi_ok, "rust_core_output");
    Set(env, object, name, value);
}

void SetBoolean(napi_env env, napi_value object, const char *name, bool flag) {
    napi_value value;
    Check(napi_get_boolean(env, flag, &value) == napi_ok, "rust_core_output");
    Set(env, object, name, value);
}

napi_value PlayerMotion(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 5);
        const auto frame = hsda_player_motion(Number(env, args[0]), Number(env, args[1]),
            Number(env, args[2]), Boolean(env, args[3]), Number(env, args[4]));
        napi_value output;
        Check(napi_create_object(env, &output) == napi_ok);
        SetNumber(env, output, "fraction", frame.fraction);
        SetNumber(env, output, "velocityY", frame.velocityY);
        SetBoolean(env, output, "finished", frame.finished);
        return output;
    });
}

napi_value ReplaceReaderLiterals(napi_env env, napi_callback_info info) {
    return TextBatch(env, info, 2, [env](const auto &rules, const auto &args) {
        auto text = Text(env, args[1]);
        RustOwned<HsdaReaderDisplay> result {hsda_reader_replace(reinterpret_cast<const uint16_t *>(text.data()),
            text.size(), rules.data(), rules.size()), hsda_reader_display_free};
        Check(result.value.text.status == 0, "reader_replace_limit");
        const auto &ranges = result.value.indents;
        napi_value output;
        Check(napi_create_array_with_length(env, 2, &output) == napi_ok);
        Check(napi_set_element(env, output, 0, TxtText(env, result.value.text)) == napi_ok);
        Check(napi_set_element(env, output, 1, Bytes(env, ranges.data, ranges.len * sizeof(uint32_t), false)) == napi_ok);
        return output;
    });
}

napi_value ReaderIndent(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto input = Text(env, args[0]);
        RustOwned<HsdaReaderDisplay> result {hsda_reader_indent(
            reinterpret_cast<const uint16_t *>(input.data()), input.size(), Uint(env, args[1])), hsda_reader_display_free};
        napi_value output;
        Check(napi_create_object(env, &output) == napi_ok, "rust_core_output");
        Set(env, output, "text", TxtText(env, result.value.text));
        const auto &indents = result.value.indents;
        Set(env, output, "indents", Bytes(env, indents.data, indents.len * sizeof(uint32_t), false));
        return output;
    });
}

template<typename T>
std::vector<T> ReaderArray(napi_env env, napi_value value, napi_typedarray_type expected) {
    // Rust slices use the view's element count. Copy while the data pointer is fresh.
    const auto count = Uint(env, Property(env, value, "length"));
    std::vector<T> values(count);
    const auto view = Typed(env, value, expected);
    if (count) std::memcpy(values.data(), view.data, count * sizeof(T));
    return values;
}

napi_value ReaderScrollOffsets(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto lines = ReaderArray<double>(env, args[0], napi_float64_array);
        auto indents = ReaderArray<uint32_t>(env, args[1], napi_uint32_array);
        return PackedOffsets(env, hsda_reader_scroll_offsets(lines.data(), lines.size(),
            indents.data(), indents.size()));
    });
}

napi_value CoreNumber(napi_env env, double value) {
    napi_value result;
    Check(napi_create_double(env, value, &result) == napi_ok);
    return result;
}

napi_value PackedDoubles(napi_env env, HsdaBuffer<double> data) {
    RustOwned<HsdaBuffer<double>> owned {data, hsda_doubles_free};
    return Bytes(env, owned.value.data, owned.value.len * sizeof(double), false);
}

napi_value ZipFooter(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto data = Typed(env, args[0], napi_uint8_array);
        return PackedDoubles(env, hsda_zip_footer(
            static_cast<const uint8_t *>(data.data), data.length,
            Uint(env, args[1])));
    });
}

napi_value MobiHeader(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto data = Typed(env, args[0], napi_uint8_array);
        return PackedOffsets(env, hsda_mobi_header(
            static_cast<const uint8_t *>(data.data), data.length,
            Uint(env, args[1]),
            Uint(env, args[2])));
    });
}

napi_value MobiCount(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto data = Typed(env, args[0], napi_uint8_array);
        return CoreNumber(env, hsda_mobi_count(
            static_cast<const uint8_t *>(data.data), data.length,
            Uint(env, args[1])));
    });
}

napi_value MedalProgress(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 4);
        auto records = Typed(env, args[0], napi_float64_array);
        return PackedDoubles(env, hsda_medal_progress(
            static_cast<const double *>(records.data), records.length / sizeof(double),
            Number(env, args[1]),
            Number(env, args[2]),
            Number(env, args[3])));
    });
}

napi_value MedalContributions(napi_env env, napi_callback_info info) {
    return TextBatch(env, info, 2, [env](const auto &input, const auto &args) {
        auto seconds = Typed(env, args[1], napi_float64_array);
        return PackedDoubles(env, hsda_medal_contributions(
            input.data(), input.size(),
            static_cast<const double *>(seconds.data), seconds.length / sizeof(double)));
    });
}

napi_value ZipDirectory(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto data = Typed(env, args[0], napi_uint8_array);
        return PackedDoubles(env, hsda_zip_directory(
            static_cast<const uint8_t *>(data.data), data.length,
            Uint(env, args[1])));
    });
}

napi_value MobiOffsets(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto table = Typed(env, args[0], napi_uint8_array);
        return PackedOffsets(env, hsda_mobi_offsets(
            static_cast<const uint8_t *>(table.data), table.length,
            Uint(env, args[1])));
    });
}

napi_value MobiMetadata(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto header = Typed(env, args[0], napi_uint8_array);
        return PackedOffsets(env, hsda_mobi_metadata(
            static_cast<const uint8_t *>(header.data), header.length,
            Uint(env, args[1])));
    });
}

napi_value MobiRecordSpans(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto data = Typed(env, args[0], napi_uint8_array);
        auto lengths = Typed(env, args[1], napi_uint32_array);
        return PackedOffsets(env, hsda_mobi_record_spans(
            static_cast<const uint8_t *>(data.data), data.length,
            static_cast<const uint32_t *>(lengths.data), lengths.length,
            Uint(env, args[2])));
    });
}

napi_value MobiFlows(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto data = Typed(env, args[0], napi_uint8_array);
        return PackedOffsets(env, hsda_mobi_flows(
            static_cast<const uint8_t *>(data.data), data.length,
            Uint(env, args[1])));
    });
}

napi_value ImportSections(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        auto content = Text(env, args[0]);
        return PackedOffsets(env, hsda_import_sections(
            reinterpret_cast<const uint16_t *>(content.data()), content.size()));
    });
}

napi_value ImportImages(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto html = Text(env, args[0]);
        return PackedOffsets(env, hsda_import_images(
            reinterpret_cast<const uint16_t *>(html.data()), html.size(),
            Boolean(env, args[1])));
    });
}

napi_value DownloadPayload(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        auto data = Typed(env, args[0], napi_uint8_array);
        return CoreNumber(env, hsda_download_payload(
            static_cast<const uint8_t *>(data.data), data.length));
    });
}

napi_value DownloadBatchSize(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        
        return CoreNumber(env, hsda_download_batch_size(
            Uint(env, args[0]),
            Uint(env, args[1]),
            Uint(env, args[2])));
    });
}

napi_value MobiFilePositions(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto html = Text(env, args[0]);
        auto positions = Typed(env, args[1], napi_float64_array);
        return PackedOffsets(env, hsda_mobi_file_positions(
            reinterpret_cast<const uint16_t *>(html.data()), html.size(),
            static_cast<const double *>(positions.data), positions.length,
            Boolean(env, args[2])));
    });
}

napi_value ReaderHeadingEnd(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto prefix = Text(env, args[0]);
        auto title = Text(env, args[1]);
        return CoreNumber(env, hsda_reader_heading_end(
            reinterpret_cast<const uint16_t *>(prefix.data()), prefix.size(),
            reinterpret_cast<const uint16_t *>(title.data()), title.size(),
            Uint(env, args[2])));
    });
}

napi_value ReaderBottomAlignment(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto parts = ReaderArray<double>(env, args[0], napi_float64_array);
        return PackedDoubles(env, hsda_reader_bottom_alignment(
            parts.data(), parts.size(), Number(env, args[1])));
    });
}

napi_value ReaderFlow(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 4);
        auto parts = ReaderArray<double>(env, args[0], napi_float64_array);
        return PackedDoubles(env, hsda_reader_flow(
            parts.data(), parts.size(),
            Number(env, args[1]), Uint(env, args[2]), Number(env, args[3])));
    });
}

napi_value ReaderPageLayout(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 8);
        auto pages = ReaderArray<uint32_t>(env, args[0], napi_uint32_array);
        auto ranges = ReaderArray<uint32_t>(env, args[1], napi_uint32_array);
        auto lines = ReaderArray<double>(env, args[2], napi_float64_array);
        auto geometry = ReaderArray<double>(env, args[3], napi_float64_array);
        auto indents = ReaderArray<uint32_t>(env, args[4], napi_uint32_array);
        return PackedDoubles(env, hsda_reader_page_layout(
            pages.data(), pages.size(),
            ranges.data(), ranges.size(),
            lines.data(), lines.size(),
            geometry.data(), geometry.size(),
            indents.data(), indents.size(),
            Uint(env, args[5]),
            Uint(env, args[6]),
            Boolean(env, args[7])));
    });
}

napi_value UsageTotals(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 4);
        auto rows = Typed(env, args[0], napi_float64_array);
        auto lifetime = Typed(env, args[1], napi_float64_array);
        // HarmonyOS reports byte lengths; Rust slices use element counts.
        return PackedDoubles(env, hsda_usage_totals(
            static_cast<const double *>(rows.data), rows.length / sizeof(double),
            static_cast<const double *>(lifetime.data), lifetime.length / sizeof(double),
            Uint(env, args[2]),
            Uint(env, args[3])));
    });
}

napi_value CacheEvictionOrder(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        auto times = Typed(env, args[0], napi_float64_array);
        return PackedOffsets(env, hsda_cache_eviction_order(
            static_cast<const double *>(times.data), times.length));
    });
}

napi_value SpeechPrefetchCount(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        auto durations = Typed(env, args[0], napi_float64_array);
        return CoreNumber(env, hsda_speech_prefetch_count(
            static_cast<const double *>(durations.data), durations.length,
            Number(env, args[1]),
            Uint(env, args[2])));
    });
}

napi_value DownloadStatus(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto states = Typed(env, args[0], napi_uint8_array);
        return CoreNumber(env, hsda_download_status(
            static_cast<const uint8_t *>(states.data), states.length,
            Boolean(env, args[1])));
    });
}

napi_value SourceUnique(napi_env env, napi_callback_info info) {
    return TextBatch(env, info, 2, [env](const auto &input, const auto &args) {
        auto tiers = Typed(env, args[1], napi_uint8_array);
        return PackedOffsets(env, hsda_source_unique(
            input.data(), input.size(),
            static_cast<const uint8_t *>(tiers.data), tiers.length));
    });
}

napi_value SourceArithmetic(napi_env env, napi_callback_info info) {
    return TextBatch(env, info, 3, [env](const auto &input, const auto &args) {
        auto rule = Text(env, args[1]);
        auto values = Typed(env, args[2], napi_float64_array);
        return CoreNumber(env, hsda_source_arithmetic(
            input.data(), input.size(),
            reinterpret_cast<const uint16_t *>(rule.data()), rule.size(),
            static_cast<const double *>(values.data), values.length));
    });
}

napi_value SourceTocMode(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto title = Text(env, args[0]);
        auto url = Text(env, args[1]);
        return CoreNumber(env, hsda_source_toc_mode(
            reinterpret_cast<const uint16_t *>(title.data()), title.size(),
            reinterpret_cast<const uint16_t *>(url.data()), url.size()));
    });
}

napi_value ReaderPageEnds(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 6);
        auto lines = ReaderArray<double>(env, args[0], napi_float64_array);
        return PackedOffsets(env, hsda_reader_page_ends(lines.data(), lines.size(),
            Uint(env, args[1]), Number(env, args[2]), Number(env, args[3]), Uint(env, args[4]), Number(env, args[5])));
    });
}

napi_value SourceTocAnchors(napi_env env, napi_callback_info info) {
    return TextBatch(env, info, 2, [env](const auto &input, const auto &args) {
        return PackedOffsets(env, hsda_source_toc_anchors(input.data(), input.size(), Boolean(env, args[1])));
    });
}

napi_value SourceTagPairs(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        auto input = Text(env, args[0]), tag = Text(env, args[1]);
        RustOwned<HsdaBuffer<uint32_t>> result {hsda_source_tag_pairs(
            reinterpret_cast<const uint16_t *>(input.data()), input.size(),
            reinterpret_cast<const uint16_t *>(tag.data()), tag.size()), hsda_offsets_free};
        auto output = Bytes(env, result.value.data, result.value.len * sizeof(uint32_t), false);
        return output;
    });
}

napi_value SpeechSplit(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 5);
        auto input = Text(env, args[0]);
        std::vector<uint32_t> boundaries(Length(env, args[1]));
        for (uint32_t i = 0; i < boundaries.size(); ++i) boundaries[i] = Uint(env, Element(env, args[1], i));
        RustOwned<HsdaBuffer<HsdaSpeechSegment>> result {hsda_speech_split(
            reinterpret_cast<const uint16_t *>(input.data()), input.size(), boundaries.data(), boundaries.size(),
            Boolean(env, args[2]), Uint(env, args[3]), Uint(env, args[4])), hsda_speech_free};
        napi_value output;
        Check(napi_create_array_with_length(env, result.value.len, &output) == napi_ok, "rust_core_output");
        for (uint32_t i = 0; i < result.value.len; ++i) {
            const auto &segment = result.value.data[i];
            napi_value item;
            Check(napi_create_object(env, &item) == napi_ok, "rust_core_output");
            Set(env, item, "text", TxtText(env, segment.text));
            SetNumber(env, item, "start", segment.start);
            SetNumber(env, item, "end", segment.end);
            SetNumber(env, item, "leadingWhitespace", segment.leadingWhitespace);
            SetNumber(env, item, "paragraphStart", segment.paragraphStart);
            SetNumber(env, item, "paragraphEnd", segment.paragraphEnd);
            Check(napi_set_element(env, output, i, item) == napi_ok, "rust_core_output");
        }
        return output;
    });
}

napi_value SourceDocument(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        auto input = Text(env, args[0]);
        RustOwned<HsdaBuffer<uint32_t>> result {hsda_source_document(
            reinterpret_cast<const uint16_t *>(input.data()), input.size()), hsda_offsets_free};
        auto output = Bytes(env, result.value.data, result.value.len * sizeof(uint32_t), false);
        return output;
    });
}

struct SubtitleInputList {
    std::vector<std::u16string> texts;
    std::vector<HsdaSubtitleInput> units;
    SubtitleInputList(napi_env env, napi_value array, const char *flag) {
        napi_valuetype type;
        Check(napi_typeof(env, array, &type) == napi_ok);
        if (type == napi_undefined || type == napi_null) return;
        const uint32_t length = Length(env, array);
        texts.reserve(length);
        units.reserve(length);
        for (uint32_t i = 0; i < length; ++i) {
            auto item = Element(env, array, i);
            texts.push_back(Text(env, Property(env, item, "text")));
            const auto &text = texts.back();
            units.push_back({{reinterpret_cast<const uint16_t *>(text.data()), text.size()},
                Number(env, Property(env, item, "startMs")), Number(env, Property(env, item, "endMs")),
                Boolean(env, Property(env, item, flag))});
        }
    }
};

napi_value SubtitleResult(napi_env env, HsdaBuffer<HsdaSubtitleSpan> buffer, const char *flag) {
    RustOwned<HsdaBuffer<HsdaSubtitleSpan>> result {buffer, hsda_subtitle_free};
    napi_value output;
    Check(napi_create_array_with_length(env, buffer.len, &output) == napi_ok, "rust_core_output");
    for (uint32_t i = 0; i < buffer.len; ++i) {
        const auto &span = buffer.data[i];
        napi_value item;
        Check(napi_create_object(env, &item) == napi_ok, "rust_core_output");
        Set(env, item, "text", TxtText(env, span.text));
        SetNumber(env, item, "startMs", span.startMs);
        SetNumber(env, item, "endMs", span.endMs);
        SetBoolean(env, item, flag, span.flag);
        Check(napi_set_element(env, output, i, item) == napi_ok, "rust_core_output");
    }
    return output;
}

napi_value SubtitleJoin(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        SubtitleInputList previous(env, args[0], "sentenceEnd"), current(env, args[1], "sentenceEnd");
        return SubtitleResult(env, hsda_subtitle_join(previous.units.data(), previous.units.size(),
            current.units.data(), current.units.size(), Number(env, args[2])), "sentenceEnd");
    });
}

napi_value SubtitlePunctuate(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 3);
        SubtitleInputList input(env, args[0], "sentenceEnd");
        auto text = Text(env, args[1]);
        return SubtitleResult(env, hsda_subtitle_punctuate(input.units.data(), input.units.size(),
            reinterpret_cast<const uint16_t *>(text.data()), text.size(), Boolean(env, args[2])), "sentenceEnd");
    });
}

void FinalizeSubtitleDictionary(napi_env, void *data, void *) { hsda_subtitle_dictionary_free(data); }

napi_value SubtitleDictionary(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 1);
        const uint32_t count = Length(env, args[0]);
        std::vector<std::u16string> texts;
        std::vector<HsdaInputText> words;
        texts.reserve(count);
        words.reserve(count);
        for (uint32_t i = 0; i < count; ++i) {
            texts.push_back(Text(env, Element(env, args[0], i)));
            const auto &text = texts.back();
            words.push_back({reinterpret_cast<const uint16_t *>(text.data()), text.size()});
        }
        std::unique_ptr<void, decltype(&hsda_subtitle_dictionary_free)> dictionary(
            hsda_subtitle_dictionary(words.data(), words.size()), hsda_subtitle_dictionary_free);
        napi_value output;
        Check(napi_create_external(env, dictionary.get(), FinalizeSubtitleDictionary, nullptr, &output) == napi_ok,
            "rust_core_output");
        dictionary.release();
        return output;
    });
}

napi_value SubtitleTimeline(napi_env env, napi_callback_info info) {
    return Call(env, [&]() {
        auto args = Args(env, info, 2);
        void *dictionary = nullptr;
        napi_valuetype type;
        Check(napi_typeof(env, args[1], &type) == napi_ok);
        if (type == napi_external) Check(napi_get_value_external(env, args[1], &dictionary) == napi_ok);
        const uint32_t count = Length(env, args[0]);
        std::vector<SubtitleInputList> annotations, cues;
        std::vector<HsdaSubtitleChunk> chunks;
        annotations.reserve(count);
        cues.reserve(count);
        chunks.reserve(count);
        for (uint32_t i = 0; i < count; ++i) {
            auto chunk = Element(env, args[0], i);
            annotations.emplace_back(env, Property(env, chunk, "annotated"), "sentenceEnd");
            cues.emplace_back(env, Property(env, chunk, "cues"), "continues");
            chunks.push_back({Uint(env, Property(env, chunk, "index")),
                annotations.back().units.data(), annotations.back().units.size(), cues.back().units.data(), cues.back().units.size()});
        }
        return SubtitleResult(env, hsda_subtitle_timeline(chunks.data(), chunks.size(), dictionary), "continues");
    });
}

napi_value Init(napi_env env, napi_value exports) {
    RegisterSpeechStream(env, exports);
    RegisterComicTranslation(env, exports);
    const napi_property_descriptor properties[] = {
        {"continuationTransfer", nullptr, ContinuationTransfer, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"zipFooter", nullptr, ZipFooter, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"mobiHeader", nullptr, MobiHeader, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"mobiCount", nullptr, MobiCount, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"medalProgress", nullptr, MedalProgress, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"medalContributions", nullptr, MedalContributions, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"zipDirectory", nullptr, ZipDirectory, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"mobiOffsets", nullptr, MobiOffsets, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"mobiMetadata", nullptr, MobiMetadata, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"mobiRecordSpans", nullptr, MobiRecordSpans, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"mobiFlows", nullptr, MobiFlows, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"importSections", nullptr, ImportSections, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"importImages", nullptr, ImportImages, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"downloadPayload", nullptr, DownloadPayload, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"downloadBatchSize", nullptr, DownloadBatchSize, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"mobiFilePositions", nullptr, MobiFilePositions, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"readerHeadingEnd", nullptr, ReaderHeadingEnd, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"readerBottomAlignment", nullptr, ReaderBottomAlignment, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"readerFlow", nullptr, ReaderFlow, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"readerPageLayout", nullptr, ReaderPageLayout, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"usageTotals", nullptr, UsageTotals, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"cacheEvictionOrder", nullptr, CacheEvictionOrder, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"speechPrefetchCount", nullptr, SpeechPrefetchCount, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"downloadStatus", nullptr, DownloadStatus, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sourceUnique", nullptr, SourceUnique, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sourceArithmetic", nullptr, SourceArithmetic, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sourceTocMode", nullptr, SourceTocMode, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"waitRuleHostReply", nullptr, WaitRuleHostReply, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"notifyRuleHostReply", nullptr, NotifyRuleHostReply, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"transformText", nullptr, Transform, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"playerMotion", nullptr, PlayerMotion, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"transformHtmlBounded", nullptr, BoundedHtml, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"cleanEpubHtml", nullptr, EpubBody, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"cleanHtmlBatch", nullptr, CleanBatch, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"replaceReaderLiterals", nullptr, ReplaceReaderLiterals, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"dialogueOffsets", nullptr, DialogueOffsets, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"searchOffsets", nullptr, Search, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"comicImageRows", nullptr, ComicImageRows, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"comicImageTiles", nullptr, ComicImageTiles, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"searchBatchOffsets", nullptr, SearchBatch, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"detectWhiteBorder", nullptr, WhiteBorder, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"encodeWave", nullptr, Wave, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"readEpubEntries", nullptr, ReadEpubEntries<false>, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"extractZipEntry", nullptr, ReadEpubEntries<true>, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"createMobiHuff", nullptr, CreateHuff, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"decodeMobiBatch", nullptr, DecodeMobi, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"releaseMobiHuff", nullptr, ReleaseHuff, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rebuildKf8", nullptr, RebuildKf8, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"createTxtImporter", nullptr, CreateTxt, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"feedTxtImporter", nullptr, FeedTxt, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"releaseTxtImporter", nullptr, ReleaseTxt, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"parseRanking", nullptr, ParseRanking, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"indentReaderText", nullptr, ReaderIndent, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"readerPageEnds", nullptr, ReaderPageEnds, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"readerScrollOffsets", nullptr, ReaderScrollOffsets, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"splitSpeechText", nullptr, SpeechSplit, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sourceTagPairs", nullptr, SourceTagPairs, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sourceDocumentIndex", nullptr, SourceDocument, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sourceTocAnchors", nullptr, SourceTocAnchors, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"createSubtitleDictionary", nullptr, SubtitleDictionary, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"joinSubtitleUnits", nullptr, SubtitleJoin, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"punctuateSubtitleUnits", nullptr, SubtitlePunctuate, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"buildSubtitleTimeline", nullptr, SubtitleTimeline, nullptr, nullptr, nullptr, napi_default, nullptr}
    };
    napi_define_properties(env, exports, sizeof(properties) / sizeof(properties[0]), properties);
    return exports;
}
napi_module module = {1, 0, nullptr, Init, "hsda_core", nullptr, {nullptr}};
}
extern "C" __attribute__((constructor)) void RegisterHsdaCore() { napi_module_register(&module); }
