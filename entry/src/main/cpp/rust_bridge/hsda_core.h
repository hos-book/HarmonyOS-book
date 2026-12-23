#pragma once
#include <cstddef>
#include <cstdint>

template<typename T> struct HsdaBuffer { T *data; size_t len; uint32_t status; };
struct HsdaInputBytes { const uint8_t *data; size_t len; };
struct HsdaInputText { const uint16_t *data; size_t len; };
struct HsdaPlayerMotion { double fraction, velocityY; bool finished; };
struct HsdaComicConfig { uint32_t heads, headSize; int64_t pad; };
using HsdaComicStep = bool (*)(void *, const int64_t *, size_t, int64_t, size_t, const float **, size_t *);
struct HsdaRankingBook {
    HsdaBuffer<uint16_t> fields[8];
    double rank, rating;
    uint32_t contentType;
};
struct HsdaRankingResult {
    HsdaBuffer<HsdaRankingBook> books;
    double fetchedAt;
    HsdaBuffer<uint16_t> dataDate;
};
struct HsdaTxtSection {
    HsdaBuffer<uint16_t> title;
    HsdaBuffer<uint16_t> content;
    bool preserveChapter;
};
struct HsdaReaderDisplay { HsdaBuffer<uint16_t> text; HsdaBuffer<uint32_t> indents; };
struct HsdaSpeechSegment {
    HsdaBuffer<uint16_t> text;
    size_t start, end, leadingWhitespace, paragraphStart, paragraphEnd;
};
struct HsdaSubtitleInput { HsdaInputText text; double startMs, endMs; bool flag; };
struct HsdaSubtitleSpan { HsdaBuffer<uint16_t> text; double startMs, endMs; bool flag; };
struct HsdaSubtitleChunk {
    uint32_t index;
    const HsdaSubtitleInput *annotated;
    size_t annotatedCount;
    const HsdaSubtitleInput *cues;
    size_t cueCount;
};

extern "C" {
void hsda_doubles_free(HsdaBuffer<double> buffer);
HsdaBuffer<double> hsda_zip_footer(const uint8_t *data, size_t dataLen,
    uint32_t part);
HsdaBuffer<uint32_t> hsda_mobi_header(const uint8_t *data, size_t dataLen,
    uint32_t count,
    uint32_t maximum);
double hsda_mobi_count(const uint8_t *data, size_t dataLen,
    uint32_t size);
HsdaBuffer<double> hsda_medal_progress(const double *records, size_t recordsLen,
    double localSeconds,
    double remoteSeconds,
    double awardedAt);
HsdaBuffer<double> hsda_medal_contributions(const HsdaInputText *keys, size_t keysLen,
    const double *seconds, size_t secondsLen);
HsdaBuffer<double> hsda_zip_directory(const uint8_t *data, size_t dataLen,
    uint32_t count);
HsdaBuffer<uint32_t> hsda_mobi_offsets(const uint8_t *table, size_t tableLen,
    uint32_t size);
HsdaBuffer<uint32_t> hsda_mobi_metadata(const uint8_t *header, size_t headerLen,
    uint32_t length);
HsdaBuffer<uint32_t> hsda_mobi_record_spans(const uint8_t *data, size_t dataLen,
    const uint32_t *lengths, size_t lengthsLen,
    uint32_t flags);
HsdaBuffer<uint32_t> hsda_mobi_flows(const uint8_t *data, size_t dataLen,
    uint32_t maximum);
HsdaBuffer<uint32_t> hsda_import_sections(const uint16_t *content, size_t contentLen);
HsdaBuffer<uint32_t> hsda_import_images(const uint16_t *html, size_t htmlLen,
    bool hybrid);
double hsda_download_payload(const uint8_t *data, size_t dataLen);
double hsda_download_batch_size(uint32_t pending,
    uint32_t running,
    uint32_t limit);
HsdaBuffer<uint32_t> hsda_mobi_file_positions(const uint16_t *html, size_t htmlLen,
    const double *positions, size_t positionsLen,
    bool utf8);
double hsda_reader_heading_end(const uint16_t *prefix, size_t prefixLen,
    const uint16_t *title, size_t titleLen,
    uint32_t length);
HsdaBuffer<double> hsda_reader_bottom_alignment(const double *parts, size_t partsLen, double height);
HsdaBuffer<double> hsda_reader_flow(const double *parts, size_t partsLen,
    double height, uint32_t tailStart, double card);
HsdaBuffer<double> hsda_reader_page_layout(const uint32_t *pages, size_t pagesLen,
    const uint32_t *ranges, size_t rangesLen,
    const double *lines, size_t linesLen,
    const double *geometry, size_t geometryLen,
    const uint32_t *indents, size_t indentsLen,
    uint32_t displayLen,
    uint32_t sourceLen,
    bool stacked);
HsdaBuffer<double> hsda_usage_totals(const double *rows, size_t rowsLen,
    const double *lifetime, size_t lifetimeLen,
    uint32_t today,
    uint32_t year);
HsdaBuffer<uint32_t> hsda_cache_eviction_order(const double *times, size_t timesLen);
double hsda_speech_prefetch_count(const double *durations, size_t durationsLen,
    double target,
    uint32_t concurrency);
double hsda_download_status(const uint8_t *states, size_t statesLen,
    bool paused);
HsdaBuffer<uint32_t> hsda_source_unique(const HsdaInputText *keys, size_t keysLen,
    const uint8_t *tiers, size_t tiersLen);
double hsda_source_arithmetic(const HsdaInputText *names, size_t namesLen,
    const uint16_t *rule, size_t ruleLen,
    const double *values, size_t valuesLen);
double hsda_source_toc_mode(const uint16_t *title, size_t titleLen,
    const uint16_t *url, size_t urlLen);
HsdaPlayerMotion hsda_player_motion(double startY, double velocityY, double travel, bool expand, double elapsedMs);
void *hsda_comic_model_create(const uint8_t *path, size_t length);
HsdaComicConfig hsda_comic_model_config(const void *model);
void hsda_comic_model_free(void *model);
HsdaBuffer<uint8_t> hsda_comic_translate(const void *model, const uint8_t *input, size_t length,
    uint32_t language, HsdaComicStep step, void *context);
HsdaRankingResult hsda_ranking(const HsdaInputText *input, bool cached, double now);
void hsda_ranking_free(HsdaRankingResult result);
HsdaBuffer<uint16_t> hsda_text(const uint16_t *input, size_t length, uint32_t operation);
HsdaBuffer<uint16_t> hsda_continuation_transfer(const uint16_t *input, size_t length);
void hsda_text_free(HsdaBuffer<uint16_t> buffer);
HsdaBuffer<uint16_t> hsda_html_bounded(const uint16_t *input, size_t length, bool encode, uint32_t timeoutMs);
HsdaBuffer<uint32_t> hsda_dialogue_offsets(const uint16_t *input, size_t length,
    const uint16_t *pairs, size_t pairLength);
HsdaBuffer<uint32_t> hsda_search(const uint16_t *input, size_t length, const uint16_t *query,
    size_t queryLength, size_t limit);
HsdaBuffer<uint32_t> hsda_comic_images(const HsdaInputText *input, size_t count, const uint8_t *needSize);
HsdaBuffer<uint32_t> hsda_comic_image_tiles(uint32_t width, uint32_t height, uint32_t targetWidth);
HsdaBuffer<uint32_t> hsda_search_batch(const HsdaInputText *input, size_t count, const uint16_t *query,
    size_t queryLength, size_t limit);
void hsda_offsets_free(HsdaBuffer<uint32_t> buffer);
HsdaBuffer<uint32_t> hsda_source_tag_pairs(const uint16_t *input, size_t length,
    const uint16_t *tag, size_t tagLength);
HsdaBuffer<uint32_t> hsda_source_document(const uint16_t *input, size_t length);
HsdaBuffer<uint32_t> hsda_source_toc_anchors(const HsdaInputText *input, size_t count, bool nested);
void hsda_white_border(const uint8_t *input, size_t length, size_t width, size_t height, double *output);
HsdaBuffer<uint8_t> hsda_wave(const float *samples, size_t length, uint32_t rate);
HsdaBuffer<uint8_t> hsda_palmdoc(const uint8_t *input, size_t length, size_t capacity);
void hsda_bytes_free(HsdaBuffer<uint8_t> buffer);
void *hsda_huff_create(const HsdaInputBytes *records, size_t count, size_t capacity, uint32_t *status);
HsdaBuffer<uint8_t> hsda_huff_unpack(void *decoder, const uint8_t *input, size_t length);
void hsda_huff_release(void *decoder);
HsdaBuffer<HsdaBuffer<uint8_t>> hsda_kf8(const uint8_t *raw, size_t length,
    const HsdaInputBytes *records, size_t count, size_t skeletonCount);
void hsda_sections_free(HsdaBuffer<HsdaBuffer<uint8_t>> buffer);
HsdaBuffer<uint16_t> hsda_epub_body(const uint16_t *text, size_t length,
    const uint16_t *prefix, size_t prefixLength, const HsdaInputText *images, size_t count);
void *hsda_txt_create(const uint16_t *title, size_t length);
HsdaBuffer<HsdaTxtSection> hsda_txt_feed(void *parser, const uint16_t *input, size_t length, bool finalChunk);
void hsda_txt_release(void *parser);
void hsda_txt_sections_free(HsdaBuffer<HsdaTxtSection> sections);
HsdaReaderDisplay hsda_reader_replace(const uint16_t *raw, size_t len, const HsdaInputText *rules, size_t count);
HsdaBuffer<uint32_t> hsda_reader_page_ends(const double *lines, size_t count, uint32_t length,
    double height, double heading, uint32_t tailOffset, double card);
HsdaBuffer<uint32_t> hsda_reader_scroll_offsets(const double *lines, size_t count,
    const uint32_t *indents, size_t indentLen);
HsdaReaderDisplay hsda_reader_indent(const uint16_t *input, size_t length, size_t hiddenPrefix);
void hsda_reader_display_free(HsdaReaderDisplay display);
HsdaBuffer<HsdaSpeechSegment> hsda_speech_split(const uint16_t *input, size_t length,
    const uint32_t *boundaries, size_t count, bool filter, size_t maxLength, size_t hardLimit);
void hsda_speech_free(HsdaBuffer<HsdaSpeechSegment> segments);
HsdaBuffer<HsdaSubtitleSpan> hsda_subtitle_join(const HsdaSubtitleInput *previous, size_t previousCount,
    const HsdaSubtitleInput *current, size_t currentCount, double boundaryMs);
HsdaBuffer<HsdaSubtitleSpan> hsda_subtitle_punctuate(const HsdaSubtitleInput *units, size_t count,
    const uint16_t *output, size_t length, bool finalChunk);
void *hsda_subtitle_dictionary(const HsdaInputText *words, size_t count);
void hsda_subtitle_dictionary_free(void *dictionary);
HsdaBuffer<HsdaSubtitleSpan> hsda_subtitle_timeline(const HsdaSubtitleChunk *chunks, size_t count,
    const void *dictionary);
void hsda_subtitle_free(HsdaBuffer<HsdaSubtitleSpan> spans);
}
