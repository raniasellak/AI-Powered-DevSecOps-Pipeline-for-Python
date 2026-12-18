import subprocess, sys, os

os.chdir(r"c:\Users\dell\Desktop\AI-Powered-DevSecOps-Pipeline-for-Python-main\AI-Powered-DevSecOps-Pipeline-for-Python-main")

r = subprocess.run(
    [sys.executable, "-m", "pytest", "tests/test_brute_force.py", "-v", "--tb=short", "--no-header"],
    capture_output=True, text=True
)
output = r.stdout + "\n" + r.stderr
with open(r"C:\Users\dell\AppData\Local\Temp\pytest_result.txt", "w", encoding="utf-8") as f:
    f.write(output)
print("EXIT CODE:", r.returncode)
print(output[-2000:])
