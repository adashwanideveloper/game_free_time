"""Draws the button icons as white SVG silhouettes into assets/ui/icons."""
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui", "icons")
W = 'fill="#fff"'
S = 'fill="none" stroke="#fff" stroke-linecap="round" stroke-linejoin="round" stroke-width="{}"'
ICONS = {
    "fist": f'<path {W} d="M14 27c0-4 6-5 8-2v-6c0-5 8-5 9 0 2-4 8-3 9 1 3-3 8-1 8 3 4-1 6 2 6 6v12c0 10-7 16-16 16h-6c-6 0-10-3-13-9l-6-14c-1-4 0-6 1-7z"/><path stroke="#000" stroke-opacity=".55" stroke-width="2.5" stroke-linecap="round" d="M31 21v11M40 22v10M48 25v8M22 26v8" fill="none"/>',
    "dodge": f'<path {S.format(6)} d="M13 40a20 20 0 1 0 6-22"/><path {W} d="M9 8l19 2-10 17z"/><circle {W} cx="33" cy="33" r="7"/>',
    "jump": f'<path {S.format(7)} d="M14 34l18-18 18 18"/><path {S.format(7)} d="M14 52l18-18 18 18" opacity=".55"/>',
    "crouch": f'<circle {W} cx="40" cy="15" r="7"/><path {S.format(8)} d="M36 27L22 34l13 9-13 11"/><path {S.format(5)} d="M35 28l8 10 9-2"/>',
    "use": f'<path {W} d="M22 34V14a4 4 0 0 1 8 0v13l1-16a4 4 0 0 1 8 0v16l2-12a4 4 0 0 1 8 1l-1 13 1-4a4 4 0 0 1 7 2c-2 16-5 32-22 32-11 0-15-7-19-15l-6-11c-2-5 5-8 8-4z"/>',
    "sprint": f'<circle {W} cx="41" cy="11" r="6.5"/><path {S.format(7)} d="M34 23l-8 14 11 8-3 14M26 38l-5 9H9"/><path {S.format(5)} d="M34 23l-12 1-6 9M36 25l7 9 10-2"/>',
    "pause": f'<path {W} d="M19 14h9v36h-9zM36 14h9v36h-9z"/>',
    "hide": f'<path {W} fill-rule="evenodd" d="M32 14c14 0 24 10 29 18-5 8-15 18-29 18S8 40 3 32c5-8 15-18 29-18zm0 7a11 11 0 1 0 0 22 11 11 0 0 0 0-22z"/><path stroke="#000" stroke-width="9" d="M12 54L54 10"/><path stroke="#fff" stroke-width="5" stroke-linecap="round" d="M12 54L54 10"/>',
    "medkit": f'<path {W} fill-rule="evenodd" d="M24 10h16l3 7h13v36H8V17h13zm3 5l-1 2h12l-1-2zm1 11v7h-7v7h7v7h8v-7h7v-7h-7v-7z"/>',
    "marker": f'<path {W} fill-rule="evenodd" d="M32 4l24 28-24 28L8 32zm0 15L20 32l12 13 12-13z"/>',
}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, body in ICONS.items():
        with open(os.path.join(OUT, name + ".svg"), "w") as f:
            f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 64 64">{body}</svg>\n')
    print(len(ICONS), "icons")
