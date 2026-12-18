"""
Test complet du flux de vérification email.
Vérifie que is_email_verified est bien passé à true après confirmation.
"""
import urllib.request
import json

# 1. Login pour obtenir le token
data = json.dumps({
    "username": "chaimacharif37@gmail.com",
    "password": "TestInvoice123!"
}).encode()

req = urllib.request.Request(
    "http://localhost:8000/auth/login",
    data=data,
    headers={"Content-Type": "application/x-www-form-urlencoded"},
    method="POST",
)

# urlencoded
data_urlencoded = "username=chaimacharif37%40gmail.com&password=TestInvoice123%21"
req = urllib.request.Request(
    "http://localhost:8000/auth/login",
    data=data_urlencoded.encode(),
    headers={"Content-Type": "application/x-www-form-urlencoded"},
    method="POST",
)

with urllib.request.urlopen(req) as resp:
    login_response = json.loads(resp.read().decode())
    access_token = login_response["access_token"]
    print("✓ Login OK")

# 2. Appel /auth/me avec le token
req2 = urllib.request.Request(
    "http://localhost:8000/auth/me",
    headers={"Authorization": f"Bearer {access_token}"},
    method="GET",
)

with urllib.request.urlopen(req2) as resp:
    me_response = json.loads(resp.read().decode())
    print(f"\n✓ Profil utilisateur :")
    print(f"  Email            : {me_response['email']}")
    print(f"  Role             : {me_response['role']}")
    print(f"  is_email_verified: {me_response['is_email_verified']}")
    print(f"  totp_enabled     : {me_response['totp_enabled']}")
    
    if me_response['is_email_verified']:
        print("\n✅ TEST REUSSI — Email vérifié avec succès")
    else:
        print("\n❌ TEST ECHOUE — Email non vérifié")
