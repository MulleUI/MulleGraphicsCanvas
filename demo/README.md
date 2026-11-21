# MulleGraphicsCanvas demos

## Kitchen sink

`kitchen-sink` renders a 1280x800 PNG covering shapes, paths, gradients,
text, transforms, images, pixels, layers and shaders. It runs headlessly
through aex-gl; no window or JavaScript host is required.

``` sh
mulle-sde craft
mulle-sde run kitchen-sink
```

This writes `kitchen-sink.png`. Use `--output file.png` to choose another
file, or `--frames N` to write `frames/kitchen-sink-NNN.png`.

## Office walk

`office` is a tiny software-3D scene on top of the Canvas 2D API. A
perspective camera projects a cubicle farm, and little yellow stick figures
walk in and out of the cubicles on looping routes. Everything is drawn with
the same `MulleGraphicsCanvas` calls you would use for 2D Canvas work.

> The live-window version of this scene now lives in
> `../MulleGraphicsWebGL/demo-uios` and builds as the `office` executable.

``` sh
mulle-sde craft
mulle-sde run office
```

This writes `office.png`. Use `--time seconds` to pick the still frame, or
`--frames N` to write `frames/office-NNN.png` (24 fps) for an animation.
`office.gif` in this directory is a generated example.

The project is configured for the aex-gl backend in
`.mulle/etc/sourcetree/aex-gl`.

## mulle-sde


## mulle-sde

This is a [mulle-sde](//github.com/mulle-sde) project. mulle-sde combines
package management with cross-platform builds via **cmake**:

| Action  | Command                               | Description                         |
|---------|---------------------------------------|-------------------------------------|
| Build   | `mulle-sde craft [--release/--debug]` | Build into a local `kitchen` folder |
| Install | `mulle-sde install --prefix /usr/local https://github.com/<|GITHUB_USER|>/demo.git` | Like `make install`         |


### Manual Installation


Install the requirements:

| Requirements                                      | Description             |
|---------------------------------------------------|-------------------------|
| [some-requirement](//github.com/some/requirement) | Some requirement        |

Install into `/usr/local`:


``` sh
cmake -B build \
      -DCMAKE_INSTALL_PREFIX=/usr/local \
      -DCMAKE_PREFIX_PATH=/usr/local \
      -DCMAKE_BUILD_TYPE=Release &&
cmake --build build --config Release &&
cmake --install build --config Release
```
