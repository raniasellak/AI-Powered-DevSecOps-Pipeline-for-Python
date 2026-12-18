import urllib.request
import json

data = json.dumps({
    "email": "chaimacharif37@gmail.com",
    "password": "TestInvoice123!"
}).encode()

req = urllib.request.Request(
    "http://localhost:8000/auth/register",
    data=data,
    headers={"Content-Type": "application/json"},
    method="POST",
)

try:
    with urllib.request.urlopen(req) as resp:
        body = json.loads(resp.read().decode())
        print("INSCRIPTION OK")
        print(f"  id               : {body['id']}")
        print(f"  email            : {body['email']}")
        print(f"  is_email_verified: {body['is_email_verified']}")
        print()
        print(">>> Verifie ta boite Gmail chaimacharif37@gmail.com")
        print(">>> Tu dois avoir recu : 'InvoicePay - Verifiez votre adresse email'")
except urllib.error.HTTPError as e:
    print(f"ERREUR HTTP {e.code}: {e.read().decode()}")
except Exception as e:
    print(f"ERREUR: {e}")
