// Downmix the first microphone channel to 24 kHz PCM16. Output stays silent.
class ChatNestPCM extends AudioWorkletProcessor {
  constructor() {
    super();
    this.phase = this.sum = this.n = this.peak = this.index = 0;
    this.samples = new Int16Array(1920);
    this.port.onmessage = () => {
      this.flush();
      this.done = true;
      this.port.postMessage("commit");
    };
  }
  flush() {
    if (this.index) this.port.postMessage({samples:this.samples.slice(0,this.index),peak:this.peak});
    this.index = this.peak = 0;
  }
  process(inputs) {
    if (this.done) return false;
    for (const sample of inputs[0][0] || []) {
      this.sum += sample;
      this.n++;
      this.phase += 24000;
      if (this.phase >= sampleRate) {
        const v = this.sum / this.n;
        this.peak = Math.max(this.peak, Math.abs(v));
        this.samples[this.index++] = Math.max(-32768, Math.min(32767, Math.round(v*32768)));
        this.phase -= sampleRate;
        this.sum = this.n = 0;
        if (this.index === this.samples.length) this.flush();
      }
    }
    return true;
  }
}
registerProcessor("chatnest-pcm", ChatNestPCM);
