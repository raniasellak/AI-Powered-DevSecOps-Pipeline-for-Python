"""Erreurs documentees dans le contrat OpenAPI (openapi.json).

Chaque route du module declare ses codes d'erreur : le contrat dit au front
et aux autres modules ce qui peut arriver, pas seulement le cas nominal.
Le format reste celui de FastAPI : {"detail": "..."}. Le 422 (validation)
est deja documente automatiquement par FastAPI.
"""

from pydantic import BaseModel


class ErrorRead(BaseModel):
    detail: str


_DESCRIPTIONS = {
    401: "Non authentifie : jeton absent, invalide ou expire.",
    403: "Role insuffisant pour cette action (ex. un recruteur qui approuve "
    "un paiement, une entreprise qui postule).",
    404: "Ressource introuvable, ou appartenant a une autre organisation : "
    "meme reponse dans les deux cas pour ne rien reveler (IDOR, R09).",
    409: "Transition d'etat impossible : deja traite, mauvais statut, doublon.",
}


def errors(*codes: int) -> dict[int, dict]:
    """Reponses d'erreur d'une route ; 401 est commun a toutes les routes."""
    return {
        code: {"model": ErrorRead, "description": _DESCRIPTIONS[code]}
        for code in (401, *codes)
    }
