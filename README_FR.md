# Guide français — candidat communautaire
Auteur : Domoniac666. Projet indépendant, non officiel. Non publiable avant qualification.

## Mise en œuvre
1. Windows 10/11, Windows PowerShell 5.1, Python 3 et client ChatGPT de bureau. Disposer d'un codex.exe natif de provenance vérifiée, déjà authentifié sur son propre compte. Les wrappers npm .cmd ne sont pas acceptés par ce candidat.
2. Extraire dans un dossier privé accessible uniquement à votre compte Windows, par exemple sous LocalAppData. Ne pas utiliser un dossier partagé ou synchronisé. Vérifier SHA256SUMS.txt. Ne pas désactiver les protections Windows.
3. Ouvrir les fenêtres ChatGPT à surveiller. Dans Windows PowerShell, depuis le dossier extrait, exécuter :
```powershell
.\Start.ps1 -CodexExe 'CHEMIN_VERIFIE\codex.exe' -PythonExe 'CHEMIN_VERIFIE\python.exe'
```
4. Un collecteur et un moteur d'identification sont lancés, puis un panneau par fenêtre vérifiée au démarrage. Pour de nouvelles fenêtres, arrêter puis relancer. Déplacer et verrouiller les panneaux selon les besoins. Entrée dans la console pour arrêter. Vérifier les avertissements de processus restants.
5. Désinstallation : après arrêt de tous les processus de cette session, supprimer uniquement le dossier extrait. Aucun démarrage automatique installé.

## Lecture et limites
Les quotas 5 h et semaine proviennent des lectures natives du client Codex, pas d'une mesure par conversation. Le collecteur interroge le service toutes les 60 s et l'historique toutes les 300 s. Coût sur quota non démontré. Les titres sont lus via UI Automation et conservés dans un cache local temporaire. Le mode affiché est un candidat, non une preuve du modèle distant. La case Codex est une consigne locale, pas un verrou. Interface du panneau actuellement française; reconnaissance des modes français/anglais partielle. Les journaux natifs et caches peuvent contenir des informations privées : ne jamais les partager. Aucun serveur de l'auteur ni télémétrie ajoutée.

## Qualification avant publication
Tester sur Windows isolé : démarrage, deux fenêtres, changement de titre, cache périmé, absence de réseau, arrêt, absence de doublons, compatibilité du binaire natif, contrôle des journaux et permissions, comparaison avec quotas officiels. Ne pas changer volontairement le mode de raisonnement. Vérifier la provenance des exécutables. Refaire un audit de sécurité et confidentialité sur le ZIP final. Licence MIT autorisée. Aucun dépôt ni suivi actif.

## RC2 — sécurité et arrêt
Utiliser exclusivement des exécutables locaux de provenance vérifiée, dans un dossier privé non partagé. Les caches principaux sont supprimés après arrêt confirmé des processus. Les journaux natifs peuvent subsister : ne jamais les publier. Le collecteur arrête uniquement son processus serveur direct ; vérifier les éventuels descendants restants. Les panneaux sont décalés au premier lancement. Interface graphique française, documentation bilingue.


## RC3 — sécurité
Utiliser PowerShell sans élévation. Les exécutables doivent avoir une signature valide ; vérifier aussi leur éditeur et provenance. Les journaux natifs propres à chaque lancement sont supprimés au mieux après arrêt du serveur direct ; en cas d’échec ou de plantage, ils peuvent subsister. Ne jamais partager le dossier utilisé. RC3 non qualifiée sous Windows ; RC2 testée en administrateur seulement. Interface française, documentation bilingue.
