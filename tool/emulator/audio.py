#!/opt/grpc/bin/python
"""Microphone and speaker of the emulator, through its gRPC API (port 8554).

    emulator-audio inject < speech.wav      play a 16-bit WAV into the microphone,
                                             followed by 1.5 s of silence
    emulator-audio record SECONDS > out.wav record the speaker (16 kHz mono)
"""

import io
import sys
import time
import wave

sys.path.insert(0, "/opt/grpc/stubs")

import grpc  # noqa: E402
import emulator_controller_pb2 as pb  # noqa: E402
import emulator_controller_pb2_grpc as rpc  # noqa: E402

FMT = pb.AudioFormat


def stub():
    channel = grpc.insecure_channel("localhost:8554")
    grpc.channel_ready_future(channel).result(timeout=10)
    return rpc.EmulatorControllerStub(channel)


def inject(data: bytes, tail_seconds: float = 1.5) -> None:
    w = wave.open(io.BytesIO(data))
    if w.getsampwidth() != 2:
        sys.exit("inject: the WAV must be 16-bit PCM")
    rate, channels = w.getframerate(), w.getnchannels()
    fmt = FMT(
        samplingRate=rate,
        channels=FMT.Mono if channels == 1 else FMT.Stereo,
        format=FMT.AUD_FMT_S16,
        mode=FMT.MODE_UNSPECIFIED,
    )
    frame = 2 * channels
    pcm = w.readframes(w.getnframes()) + bytes(int(rate * tail_seconds) * frame)
    size = rate // 50 * frame  # 20 ms packets

    def packets():
        for i in range(0, len(pcm), size):
            yield pb.AudioPacket(
                format=fmt, timestamp=int(time.time() * 1e6), audio=pcm[i : i + size]
            )

    stub().injectAudio(packets())


def record(seconds: float) -> bytes:
    fmt = FMT(samplingRate=16000, channels=FMT.Mono, format=FMT.AUD_FMT_S16)
    pcm = bytearray()
    try:
        for packet in stub().streamAudio(fmt, timeout=seconds):
            pcm += packet.audio
    except grpc.RpcError as e:
        if e.code() != grpc.StatusCode.DEADLINE_EXCEEDED:
            raise
    out = io.BytesIO()
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(16000)
        w.writeframes(bytes(pcm))
    return out.getvalue()


if __name__ == "__main__":
    if len(sys.argv) == 2 and sys.argv[1] == "inject":
        inject(sys.stdin.buffer.read())
    elif len(sys.argv) == 3 and sys.argv[1] == "record":
        sys.stdout.buffer.write(record(float(sys.argv[2])))
    else:
        sys.exit(__doc__)
