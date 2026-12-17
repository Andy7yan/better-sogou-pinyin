"""Standard Hanyu Pinyin syllable table and a full-segmentation test.

A string that can be split entirely into syllables may surface Chinese candidates when typed
in Sogou's Chinese mode, so English entries matching it are treated as potential collisions.
The interjection syllables n / ng / m are left out on purpose.
"""

from functools import lru_cache

_SYLLABLES = """
a ai an ang ao
ba bai ban bang bao bei ben beng bi bian biao bie bin bing bo bu
ca cai can cang cao ce cen ceng cha chai chan chang chao che chen cheng chi chong chou chu chua
chuai chuan chuang chui chun chuo ci cong cou cu cuan cui cun cuo
da dai dan dang dao de dei den deng di dia dian diao die ding diu dong dou du duan dui dun duo
e ei en eng er
fa fan fang fei fen feng fo fou fu
ga gai gan gang gao ge gei gen geng gong gou gu gua guai guan guang gui gun guo
ha hai han hang hao he hei hen heng hong hou hu hua huai huan huang hui hun huo
ji jia jian jiang jiao jie jin jing jiong jiu ju juan jue jun
ka kai kan kang kao ke kei ken keng kong kou ku kua kuai kuan kuang kui kun kuo
la lai lan lang lao le lei leng li lia lian liang liao lie lin ling liu lo long lou lu luan lun
luo lv lve lue
ma mai man mang mao me mei men meng mi mian miao mie min ming miu mo mou mu
na nai nan nang nao ne nei nen neng ni nian niang niao nie nin ning niu nong nou nu nuan nuo nv
nve nue
o ou
pa pai pan pang pao pei pen peng pi pian piao pie pin ping po pou pu
qi qia qian qiang qiao qie qin qing qiong qiu qu quan que qun
ran rang rao re ren reng ri rong rou ru rua ruan rui run ruo
sa sai san sang sao se sen seng sha shai shan shang shao she shei shen sheng shi shou shu shua
shuai shuan shuang shui shun shuo si song sou su suan sui sun suo
ta tai tan tang tao te teng ti tian tiao tie ting tong tou tu tuan tui tun tuo
wa wai wan wang wei wen weng wo wu
xi xia xian xiang xiao xie xin xing xiong xiu xu xuan xue xun
ya yan yang yao ye yi yin ying yo yong you yu yuan yue yun
za zai zan zang zao ze zei zen zeng zha zhai zhan zhang zhao zhe zhei zhen zheng zhi zhong zhou
zhu zhua zhuai zhuan zhuang zhui zhun zhuo zi zong zou zu zuan zui zun zuo
"""

SYLLABLES = frozenset(_SYLLABLES.split())
_MAX = max(len(s) for s in SYLLABLES)


@lru_cache(maxsize=65536)
def is_full_pinyin(text: str) -> bool:
    """True when the lower-cased letters split completely into pinyin syllables."""
    s = text.lower()
    if not s or not s.isascii() or not s.isalpha():
        return False
    n = len(s)
    ok = [False] * (n + 1)
    ok[0] = True
    for i in range(n):
        if not ok[i]:
            continue
        for j in range(i + 1, min(n, i + _MAX) + 1):
            if s[i:j] in SYLLABLES:
                ok[j] = True
    return ok[n]


@lru_cache(maxsize=65536)
def min_pinyin_syllables(text: str):
    """Fewest syllables needed to spell the string as pinyin, or None when it cannot be spelled.

    Everyday Chinese input in full pinyin is mostly one or two syllables ("women", "he", "shijian"),
    so an English word that spells as one or two syllables is the case most likely to shadow Chinese.
    """
    s = text.lower()
    if not s or not s.isascii() or not s.isalpha():
        return None
    n = len(s)
    best = [None] * (n + 1)
    best[0] = 0
    for i in range(n):
        if best[i] is None:
            continue
        for j in range(i + 1, min(n, i + _MAX) + 1):
            if s[i:j] in SYLLABLES and (best[j] is None or best[i] + 1 < best[j]):
                best[j] = best[i] + 1
    return best[n]


def shadows_everyday_pinyin(text: str, max_syllables: int = 2) -> bool:
    k = min_pinyin_syllables(text)
    return k is not None and k <= max_syllables


def is_pinyin_syllable(text: str) -> bool:
    return text.lower() in SYLLABLES
