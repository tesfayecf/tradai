import os, subprocess, time
print("cores", os.cpu_count(), flush=True)
t = time.time(); import jax; print("jax", jax.__version__, jax.devices()[:2], len(jax.devices()), f"{time.time() - t:.0f} s", flush=True)
print(subprocess.run("pip list 2>/dev/null | grep -iE '^(torch|torch.xla|flax|optax|transformers|jax|sentencepiece|libtpu) '; free -g | head -2", shell=True, capture_output=True, text=True).stdout)
print("PROBE-DONE")
