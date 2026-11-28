# Fluxo de Imagem Personalizada (`rotchajunior/shed`)

## Estrutura de branches
- `main`: espelho limpo de `upstream` (`muxshed/shed`). Não faça commits diretos aqui.
- `custom`: branch com suas personalizações + workflow `.github/workflows/custom-image.yml`.

## Publicar uma nova imagem personalizada
Qualquer `git push origin custom` (ou tag `custom-*`, ou disparo manual em *Actions → Custom Docker Image*) compila e publica automaticamente no GHCR:
- `ghcr.io/rotchajunior/shed:custom`
- `ghcr.io/rotchajunior/shed:custom-<sha>`

## Sincronizar com atualizações do projeto original (`upstream`)
```bash
cd /root/tools/shed
git fetch upstream
git checkout main
git merge --ff-only upstream/main
git push origin main

git checkout custom
git rebase main   # ou: git merge main
git push origin custom --force-with-lease   # (se usou rebase)
```

## Usar no Portainer (VPS)
No seu `docker-compose.yml` do Portainer, troque apenas a linha `image:`:
```yaml
image: ghcr.io/rotchajunior/shed:custom
```
*(Na primeira publicação, verifique em GitHub → Packages → `shed` → Package settings se a visibilidade está como **Public** para que o Portainer consiga baixar sem precisar configurar login GHCR.)*
