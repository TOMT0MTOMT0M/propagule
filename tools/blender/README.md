# Modèles générés avec Blender

Blender 5.0.1 (`T:\blander\blender.exe`), sans module ni serveur. Depuis la racine du dépôt :

```
"T:/blander/blender.exe" --background --python tools/blender/rocks.py
```

Sortie : `godot/landscape/models/rock_0..4.glb` et `pebbles_0.glb` (LOD0 sous 3 000 triangles,
LOD1). Tout est calculé, aucune source tierce. Graines fixes : la sortie est reproductible.
