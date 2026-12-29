"""The traditional Japanese name of a color, which a new terminal greets with (zsh/.zshrc).

Names and values as irocore.com lists them. Most names end in -iro, "color"; it is left out.
"""
import grade

# value: (name, what it is the color of)
NAMES = {
    # Reds and pinks
    "#b7282e": ("akane", "madder root"), "#e2421f": ("momiji", "autumn leaves"),
    "#e94709": ("shu", "vermilion"), "#e1344c": ("beni", "safflower red"),
    "#c92e36": ("zakuro", "pomegranates"), "#bb5561": ("ichigo", "strawberries"),
    "#e73275": ("bara", "roses"), "#e02c87": ("tsutsuji", "azaleas"),
    "#e24f93": ("hagi", "bush clover"), "#e86b79": ("kobai", "red plum blossom"),
    "#ef8468": ("sango", "coral"), "#f4a583": ("sake", "salmon"),
    "#f58f98": ("momo", "peach"), "#f3a696": ("toki", "the crested ibis"),
    "#eebbcb": ("nadeshiko", "wild pinks"),
    # Oranges, yellows and browns
    "#de6a1c": ("kaki", "persimmon"), "#ee7800": ("daidai", "bitter orange"),
    "#f08300": ("mikan", "mandarins"), "#f4a466": ("anzu", "apricot"),
    "#f19072": ("shinonome", "daybreak"), "#ea930a": ("kohaku", "amber"),
    "#cd6118": ("ame", "syrup"), "#f8b400": ("yamabuki", "kerria flowers"),
    "#fcca00": ("himawari", "sunflowers"), "#ffe200": ("tanpopo", "dandelions"),
    "#eec362": ("tomorokoshi", "sweetcorn"), "#ffdf85": ("tamago", "egg yolk"),
    "#ecdf2b": ("remon", "lemons"), "#d0af4c": ("karashi", "mustard"),
    "#e4a343": ("komugi", "wheat"), "#e3c576": ("mugiwara", "straw"),
    "#d9972f": ("kitsune", "foxes"), "#bf794e": ("rakuda", "camels"),
    "#aa5c3f": ("renga", "brick"), "#a86f4c": ("kurumi", "walnuts"),
    "#965042": ("cha", "brewed tea"), "#762f07": ("kuri", "chestnuts"),
    # Greens
    "#e8ec98": ("wakame", "young buds"), "#ccde68": ("wakana", "spring greens"),
    "#abc900": ("wakakusa", "young grass"), "#a4ca68": ("wakaba", "young leaves"),
    "#86b81b": ("moegi", "new shoots"), "#adb445": ("yanagi", "willow leaves"),
    "#838b0d": ("uguisu", "the bush warbler"), "#78882d": ("koke", "moss"),
    "#7b8d42": ("kusa", "grass"), "#769164": ("oitake", "old bamboo"),
    "#7cc28e": ("wakatake", "young bamboo"),
    "#7ebea5": ("seiji", "celadon"), "#22825d": ("tokusa", "horsetail"),
    "#006428": ("tokiwa", "evergreens"),
    # Blues
    "#00a5bf": ("asagi", "young leeks"), "#5ac2d9": ("shinbashi", "old Shinbashi's kimonos"),
    "#7fcce3": ("mizu", "water"), "#bce1df": ("usumizu", "shallow water"),
    "#73b8e2": ("sora", "the sky"), "#71a4d9": ("tsuyukusa", "dayflowers"),
    "#82a9da": ("usuhana", "pale dayflowers"), "#0086cc": ("ama", "the heavens"),
    "#005baa": ("gunjo", "ultramarine"), "#004898": ("ruri", "lapis lazuli"),
    "#004c71": ("ai", "indigo"),
    # Purples
    "#baa7cc": ("fuji", "wisteria"), "#aa89bd": ("aoi", "hollyhocks"),
    "#968abd": ("shion", "asters"), "#6967ab": ("rindo", "gentians"),
    "#7065a3": ("sumire", "violets"), "#624498": ("kikyo", "bellflowers"),
    "#b168a8": ("ayame", "irises"), "#d283a7": ("mukuge", "rose of Sharon"),
    # Whites and grays
    "#fbfbf6": ("unohana", "deutzia blossom"), "#fdfcf5": ("shirayuri", "white lilies"),
    "#fffffc": ("gofun", "powdered shell"), "#f7efe3": ("kinari", "unbleached cloth"),
    "#f8eed1": ("torinoko", "eggshell"), "#e9eaf5": ("shirosumire", "white violets"),
    "#d3dbe2": ("hakudo", "white bronze"), "#c7b897": ("ama", "flax"),
    "#a9a08a": ("suna", "sand"), "#c0c0c0": ("gin", "silver"),
    "#9ea1a3": ("suzu", "tin"), "#9f9d9a": ("hai", "ash"),
    "#7d7d7d": ("nezumi", "mice"), "#595045": ("keshizumi", "charcoal"),
    "#322b29": ("sumi", "ink"),
}


def nearest(hex_code: str) -> tuple[str, str]:
    """The (name, what it is the color of) that looks most like `hex_code`."""
    want = grade.oklab(hex_code)

    def distance(value: str) -> float:
        L, a, b = (x - y for x, y in zip(grade.oklab(value), want, strict=True))
        # Half the weight for lightness: a pale violet is called a violet, not a pale blue
        return (L / 2) ** 2 + a ** 2 + b ** 2
    return NAMES[min(NAMES, key=distance)]
