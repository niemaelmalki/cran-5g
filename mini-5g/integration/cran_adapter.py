import subprocess, uuid

UE, DN, MARK = "mini5g-ue-1", "172.30.12.10", "[CU] Reçu : "

def ue(*args):
    return subprocess.run(["docker", "exec", UE, *args])

ue("ip", "route", "replace", f"{DN}/32", "dev", "uesimtun0").check_returncode()
logs = subprocess.Popen(["docker", "logs", "-f", "--tail", "0", "cran-cu"],
                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
run, sent, ok = uuid.uuid4().hex[:6], 0, 0
try:
    for line in logs.stdout:
        if MARK not in line:
            continue
        sent += 1
        msg = f"{run}-{sent} {line.split(MARK, 1)[1].strip()}"
        r = ue("curl", "-sS", "--fail", "--max-time", "3", "--interface", "uesimtun0",
               "--data-raw", msg, f"http://{DN}:8090/")
        ok += r.returncode == 0
        print("OK" if r.returncode == 0 else "ECHEC", msg, flush=True)
except KeyboardInterrupt:
    pass
finally:
    logs.terminate()
    print(f"\nTentatives : {sent}, réussies : {ok}, échecs : {sent - ok}")
