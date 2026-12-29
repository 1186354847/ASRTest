import { fileIo as fs, ReadOptions } from '@kit.CoreFileKit';

export class PcmToWavUtil {
  //采样率
  private mSampleRate: number = 0
  // 声道数
  private mChannel: number = 0;

  /**
   * @param sampleRate  sample rate、采样率
   * @param channel     channel、声道
   */
  constructor(sampleRate: number, channel: number) {
    this.mSampleRate = sampleRate;
    this.mChannel = channel;
  }

  /**
   * pcm文件转wav文件函数
   * 输入和输出文件由调用方关闭。
   */
  public async pcmToWav(inFile: fs.File, outFile: fs.File): Promise<number> {
    const byteRate: number = 16 * this.mSampleRate * this.mChannel / 8;
    const audioDataSize: number = (await fs.stat(inFile.fd)).size;
    await this.writeWaveFileHeader(outFile, audioDataSize, audioDataSize + 36, byteRate);
    await this.writePcmData(inFile, outFile, audioDataSize);
    return Math.round(audioDataSize / byteRate);
  }

  private async writePcmData(inFile: fs.File, outFile: fs.File, audioDataSize: number): Promise<void> {
    const data: ArrayBuffer = new ArrayBuffer(Math.min(audioDataSize, 128 * 1024));
    let readSize: number = 0;
    while (readSize < audioDataSize) {
      const options: ReadOptions = {
        offset: readSize,
        length: Math.min(data.byteLength, audioDataSize - readSize)
      };
      const readLen: number = await fs.read(inFile.fd, data, options);
      if (readLen === 0) {
        throw new Error('Unexpected end of PCM file');
      }
      await this.writeAll(outFile, readLen === data.byteLength ? data : data.slice(0, readLen));
      readSize += readLen;
    }
  }

  private async writeAll(outFile: fs.File, data: ArrayBuffer): Promise<void> {
    let written: number = 0;
    while (written < data.byteLength) {
      const size: number = await fs.write(outFile.fd, written === 0 ? data : data.slice(written));
      if (size === 0) {
        throw new Error('Failed to write WAV file');
      }
      written += size;
    }
  }

  //写入wav文件头函数
  private async writeWaveFileHeader(
    out: fs.File,
    audioDataSize: number,
    totalDataLen: number,
    byteRate: number
  ): Promise<void> {
    const header = new ArrayBuffer(44);
    const dv = new DataView(header);
    const bitsPerSample = 16; // 当前位深是16

    // 写入RIFF块
    this.writeString(dv, 0, 'RIFF');
    dv.setUint32(4, totalDataLen, true);
    this.writeString(dv, 8, 'WAVE');

    // 写入fmt块
    this.writeString(dv, 12, 'fmt ');
    dv.setUint32(16, 16, true); // fmt块大小
    dv.setUint16(20, 1, true); // 格式类别 (PCM)
    dv.setUint16(22, this.mChannel, true); // 通道数
    dv.setUint32(24, this.mSampleRate, true); // 采样率
    dv.setUint32(28, byteRate, true); // ByteRate 码率
    dv.setUint16(32, this.mChannel * bitsPerSample / 8, true); // BlockAlign
    dv.setUint16(34, bitsPerSample, true); // 位深

    // 写入data块
    this.writeString(dv, 36, 'data');
    dv.setUint32(40, audioDataSize, true); // 数据块大小
    // 写入
    await this.writeAll(out, header);
  }

  private writeString(dv: DataView, offset: number, str: string) {
    for (let i = 0; i < str.length; i++) {
      dv.setUint8(offset + i, str.charCodeAt(i));
    }
  }
}


function pcm2Db(buffer: ArrayBuffer): number {
  // 获取一个 Int32Array 类型的视图，该视图将数组缓冲区解释为带符号 32 位整数数组
  const intArray = new Int32Array(buffer);
  let sum: number = 0;
  for (let i = 0; i < intArray.length; i++) {
    let sample: number = intArray[i] / 32768;
    sum += sample * sample;
  }
  let rms = Math.sqrt(sum / buffer.byteLength);
  return 20 * Math.log10(rms);
}