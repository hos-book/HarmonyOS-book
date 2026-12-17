import { worker, MessageEvents } from '@kit.ArkTS';
import { OfflineTts, OfflineTtsConfig } from 'sherpa_onnx';
import { generateMatchaPcm } from 'libsubtitle_audio.so';
import { MatchaWorkerRequest, MatchaWorkerResponse } from '../model/MatchaWorkerMessage';

const port = worker.workerPort;
let engine: OfflineTts | null = null;

port.onmessage = (event: MessageEvents): void => {
  const request: MatchaWorkerRequest = event.data;
  if (request.shutdown) {
    engine = null;
    port.close();
    return;
  }
  const response = new MatchaWorkerResponse();
  try {
    if (engine === null) {
      const config = new OfflineTtsConfig();
      const directory = request.directory;
      config.model.matcha.acousticModel = `${directory}/model.onnx`;
      config.model.matcha.vocoder = `${directory}/vocos-22khz-univ.onnx`;
      config.model.matcha.lexicon = `${directory}/lexicon.txt`;
      config.model.matcha.tokens = `${directory}/tokens.txt`;
      config.model.matcha.dictDir = `${directory}/dict`;
      config.model.numThreads = 2;
      config.model.provider = 'cpu';
      config.ruleFsts = `${directory}/date.fst,${directory}/number.fst,${directory}/phone.fst`;
      engine = new OfflineTts(config);
    }
    response.pcm = generateMatchaPcm(engine, request.text);
    response.sampleRate = engine.sampleRate;
  } catch (error) { response.error = error instanceof Error ? error.message : 'matcha_synthesis_failed'; }
  port.postMessage(response, [response.pcm]);
};
