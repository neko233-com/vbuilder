# Third-Party Notices

vbuilder is an original pure-Wang implementation. This file records conceptual
inspirations and third-party dependencies with their licenses. No code, grammar tables,
flag conventions, JSON field layouts, or scene recipes from any referenced project are
copied into vbuilder.

## Conceptual / product inspirations

### Bob — https://github.com/Bndrwe/bob

vbuilder's code-driven modeling workflow and the idea of an agent-friendly geometry script
were conceptually inspired by Bob. No Bob source code, `spec.txt` text, grammar tables, flag
conventions, JSON layout, or scene recipes are included.

Bob is released under the MIT License:

> MIT License
>
> Copyright (c) 2026 Andrew
>
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

### Sculta — https://github.com/wrong-nebula/sculta

Sculta is referenced only as a historical pipe-script concept. vbuilder-pipe is an original
grammar with an explicit `|>` operator. **No Sculta source code, grammar text, or syntax
design is included in vbuilder**; the association is general product inspiration only.
Because Sculta is GPL-3.0, this separation keeps vbuilder free of any GPL code
contamination.

### CSG (constructive solid geometry)

Binary-space-partition constructive solid geometry is a classic public-domain area of
research. vbuilder's `src/Csg.wang` is an original pure-Wang implementation. No CSG library
source code (including any JavaScript CSG implementation) has been copied; only the
general algorithmic concepts are used.

## Runtime / GUI dependencies

### wang-gui — https://github.com/neko233-com/wang-gui

The interactive GUI layer builds on the `wang-gui` native OpenGL UI library, pinned in this
repository's `wang.toml` to a released tag. `wang-gui` is distributed under its own license;
see that repository for the license text and terms. vbuilder's headless CLI and MCP server do
not import the GUI module.
