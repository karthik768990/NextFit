"""What a garment photo tells us: type, colour name, tone and the short text the shirt model needs."""
import math

# type key: (slot, name used in descriptions, texts for the picture classifier)
TYPES = {
    "shirt": ("top", "button-up shirt", ["a photo of a button-up shirt with a collar and buttons down the front", "a photo of a checked or printed casual shirt with collar and buttons", "a photo of a formal dress shirt"]),
    "tshirt": ("top", "t-shirt", ["a photo of a short-sleeve t-shirt", "a photo of a plain crew-neck t-shirt", "a photo of a polo t-shirt", "a photo of a long-sleeve t-shirt"]),
    "sweatshirt": ("top", "crew-neck sweatshirt", ["a photo of a thick long-sleeve sweatshirt with ribbed cuffs", "a photo of a knitted sweater", "a photo of a henley or turtleneck sweater"]),
    "hoodie": ("top", "hoodie", ["a photo of a hoodie with a hood", "a photo of a zip-up hoodie"]),
    "cotton_pants": ("bottom", "cotton trousers", ["a photo of cotton chino trousers", "a photo of formal dress trousers"]),
    "jeans": ("bottom", "jeans", ["a photo of denim jeans", "a photo of grey or black denim jeans", "a photo of five-pocket jeans"]),
    "cargo": ("bottom", "cargo trousers", ["a photo of cargo pants with large side pockets on the legs"]),
    "sneaker": ("footwear", "sneakers", ["a photo of sneakers", "a photo of a sports shoe"]),
    "slipper": ("footwear", "leather slippers", ["a photo of leather slippers", "a photo of leather sandals"]),
    "boots": ("footwear", "boots", ["a photo of leather boots", "a photo of ankle boots"]),
    "shoes": ("footwear", "leather shoes", ["a photo of leather loafers", "a photo of formal leather shoes"]),
    "watch": ("watch", "metal link wristwatch", ["a photo of a wristwatch with a metal link bracelet", "a photo of a wristwatch"]),
}
# Top, bottom or footwear first, on the cut-out garment: comparing all kinds on the whole photo took a dark shirt for jeans.
GROUPS = {
    "top": ["a photo of a shirt, t-shirt, sweater or hoodie", "a photo of clothing for the upper body with sleeves"],
    "bottom": ["a photo of trousers, jeans or pants", "a photo of clothing for the legs"],
    "footwear": ["a photo of shoes", "a photo of footwear"],
    "watch": ["a photo of a wristwatch", "a photo of a watch with a metal strap"],
}
# name: L, a, b
COLOURS = {
    "black": (12, 0, 0), "charcoal": (28, 0, -2), "dark grey": (40, 0, 0), "grey": (58, 0, 0), "light grey": (78, 0, 0), "white": (95, 0, 1),
    "navy": (18, 6, -26), "dark blue": (30, 10, -38), "blue": (45, 12, -50), "light blue": (75, -4, -20), "sky blue": (68, -8, -32), "denim blue": (42, -2, -20),
    "burgundy": (22, 28, 9), "red": (45, 62, 42), "pink": (75, 28, 5), "orange": (65, 40, 60), "rust": (42, 36, 38),
    "yellow": (85, 2, 65), "mustard": (65, 10, 55), "green": (45, -38, 28), "dark green": (26, -18, 9), "olive": (42, -7, 24), "teal": (42, -26, -8),
    "purple": (35, 38, -34), "lavender": (72, 14, -20), "brown": (32, 14, 20), "dark brown": (20, 8, 10), "tan": (60, 12, 28), "beige": (78, 3, 15), "khaki": (62, 3, 24), "cream": (91, 1, 10),
}
DARK_BELOW, LIGHT_ABOVE = 42.0, 66.0  # lightness of the main colour; starting values, checked on the test garments


def tone(lab):
    return "dark" if lab[0] < DARK_BELOW else "light" if lab[0] > LIGHT_ABOVE else "medium"


def colour_name(lab):
    # Hue matters more than lightness, or a dark navy ends up as "black".
    return min(COLOURS, key=lambda n: math.dist((lab[0] * 0.7, lab[1], lab[2]), (COLOURS[n][0] * 0.7, *COLOURS[n][1:])))


def describe(kind, lab, layer=False):
    # Bare metal: a light grey watch is silver, a dark one black.
    grey = kind == "watch" and math.hypot(lab[1], lab[2]) < 12
    text = f"{('silver' if lab[0] > DARK_BELOW else 'black') if grey else colour_name(lab)} {TYPES[kind][1]}"
    if kind == "shirt":
        text += " with collar and front buttons"
    return f"an open unbuttoned {text} worn over a t-shirt" if layer else text if TYPES[kind][0] != "top" else f"a {text}"
