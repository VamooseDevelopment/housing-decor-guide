-- HDGR_SearchLexicon.lua (hand-curated: edit it here)
-- What a player's own words mean to the decor search. English: HDG's facets and vision words
-- are English on every client. Read through HDG.SearchReader (UI/HDGR_SearchReader.lua).
--
--   same     word=words that decor is found by, best first. They are looked for beside the word,
--            never instead of it
--   filler   words that say nothing of a decor
--   filters  words that are one of the Decor filters' ticks (Core/HDGR_DecorFilters.lua),
--            the longer phrase first
--   real     other English words that no decor is found by: "size" is no typo of "side"
--   nots     leave out decor with the word after it: "rug not red", "lamps without candles"
--   ors      either of the words beside it: "red or blue rug"
--
-- gate/addons/hdg/test_search_reader.lua checks that every word on the right finds decor.

HDGR_SearchLexicon = {
    same = [[
abandoned=ruin,overgrown
african=tribal,savanna
antique=ancient,vintage,worn
aqua=teal,turquoise
armour=armor
armoury=armory
asian=pandaren
axes=axe
bamboo=pandaren
barstool=stool
basic=simple
beige=tan
big=large,huge
birthday=festive,party
bland=simple
blinds=curtain,drape
bookends=book
bookshelves=bookshelf,bookcase
broomstick=broom
burgundy=crimson,wine
cave=cavern
children=nursery,toy
chinese=pandaren
church=holy,pew,altar
classy=elegant
clean=polished
closet=wardrobe,armoire
cold=ice,frost
colorful=vivid
colourful=vivid
comfortable=cozy,cushioned
comfy=cozy,cushioned
cooker=stove,oven
cosy=cozy
country=farmhouse
countryside=farmhouse
cream=ivory
cutlery=knife,fork
cyan=teal,turquoise
damaged=broken
darker=dark
dead=undead,bone
destroyed=broken,ruin
dirty=weathered,worn
dishes=dish,plate
drawers=drawer,dresser
dustbin=bin,trash
duvet=blanket,quilt
egyptian=uldum,tolvir
evil=demonic,sinister
expensive=opulent,lavish
fancy=ornate,elegant,opulent,lavish
faucet=tap,spigot
fireplace=hearth,mantel
frozen=ice,frost
furry=fur,pelt
futuristic=mechanical,tech
garbage=bin,trash
ghost=ghostly,haunted
giant=huge
glasses=glass,goblet
glassware=glass,goblet
glittery=glowing,gem
gloomy=spooky,gothic
goth=gothic
graveyard=cemetery,gravestone,tombstone
grey=gray
grimy=weathered,worn
guitar=instrument
hexagon=hexagonal
historic=ancient
homely=cozy
homey=cozy
horror=spooky,creepy
hottub=tub,bath
icy=ice,frost
indigo=violet
jacuzzi=tub,bath
jail=prison,cage
japanese=pandaren,pagoda
jewellery=jewelry
kids=nursery,toy
knightly=knight,heraldic
leaves=leaf
library=study
lilac=lavender,violet
little=small,tiny
living=lounge
livingroom=lounge
loo=toilet
luxurious=opulent,lavish
luxury=opulent,lavish
magical=arcane
maroon=crimson
massive=huge
medieval=castle,heraldic
metallic=metal
mini=miniature,tiny
minimal=simple
minimalist=simple
moody=gothic
multicolored=vivid
mystical=magical,arcane
mythical=magical
native=tribal
navy=blue
neon=glowing,vivid
noble=royal
nordic=vrykul,viking
norse=vrykul,viking
oriental=pandaren
pan=cookware,cookpot
pans=cookware,cookpot
photo=picture,portrait
photograph=picture,portrait
picture=painting,portrait,poster
pictures=painting,portrait,poster
placemat=tablecloth
playground=swing,toy
posh=opulent,elegant
print=poster,painting
rainbow=vivid
regal=royal
religious=holy,shrine
restaurant=dining,tavern
rich=opulent,lavish
ruined=ruin,broken
sauna=spa,bath
scary=spooky,creepy
scientific=laboratory
scifi=mechanical,tech
science=laboratory
seaside=beach,nautical
shabby=worn,weathered
shadowy=shadow
shelves=shelf
shiny=polished
sinister=demonic,creepy
skeleton=bone,skull
snowy=snow
sparkling=glowing,gem
sparkly=glowing,gem
staircase=stairs,steps
stylish=elegant
sunny=sun,sunburst
tap=spigot
theatre=theater
toilet=outhouse
trash=bin
trashcan=bin,trash
triangle=triangular
trophies=trophy
umbrella=parasol,sunshade
undersea=nautical,coral
vintage=worn,classic
wardrobe=armoire,closet
washroom=bathroom
witchy=witch,witchcraft
wizard=mage,arcane
xmas=christmas
zombie=undead
]],
    filler = " a an the of for in on at to with and but my your our his her their some any that this these those i im me we it is are be "
        .. "what which who how when there has have had was were will would should does did am if so as by from into very really just also "
        .. "want need show find where can could do you buy get please something anything stuff thing things item items "
        .. "decor decoration decorations furniture piece pieces kind type like color colors colour colours colored coloured ",
    filters = {
        { "dont have", "status:uncollected" }, { "dont own", "status:uncollected" }, { "havent got", "status:uncollected" },
        { "not collected", "status:uncollected" }, { "not owned", "status:uncollected" }, { "not got", "status:uncollected" },
        { "not have", "status:uncollected" }, { "not own", "status:uncollected" },
        { "uncollected", "status:uncollected" }, { "unowned", "status:uncollected" }, { "missing", "status:uncollected" },
        { "i have", "status:collected" }, { "i own", "status:collected" }, { "collected", "status:collected" }, { "owned", "status:collected" },
        { "favorite", "status:favorites" }, { "favorites", "status:favorites" }, { "favourite", "status:favorites" }, { "favourites", "status:favorites" },
        { "dyeable", "status:dyeable" }, { "dyed", "status:dyed" }, { "placed", "status:placed" },
        { "craftable", "source:CRAFT" }, { "crafted", "source:CRAFT" }, { "quest", "source:QUEST" }, { "quests", "source:QUEST" },
        { "achievement", "source:ACH" }, { "achievements", "source:ACH" },
        { "indoor", "where:indoor" }, { "indoors", "where:indoor" }, { "inside", "where:indoor" },
        { "outside", "where:outdoor" },
    },
    real = [[ about above across addon again against almost alone along alphabet already although always among amount
another answer anyone anyway apart around asked away balloon balloons became because become beehive been
began behind being believe below beside besides best better between beyond body bring brought budget busy
calendar called came camera cannot center central certain change character cheap cheaper cheapest chocolate
choose chosen closer coming compare computer contemporary cookie cost costs cowboy crab crystalball current
daily deal decide depend design different difficult dishwasher dolphin done down early earn easily easy
either else enough entire equal especially evening every everyone everything everywhere exact exactly
example expansion extra fact famous faster feel feels fell felt female final finally finish fixed flute
follow free freezer fridge friend friends frog fully funny further gave general getting glad goat goes going
gone goose greater greatest group guess happen happy hardly having height hello help helps higher honest
however hundred important instead interesting itself kept kinda knew know known later latest least leave
level liked lime listed local longer looked lowest male many matched matching matter maybe meant medal meet
melon microwave might minute mogul money month morning most move much must myself mythic named napkin nearby
nearly neat needed neighborhood neither never newer newest next nice nicer nicest nobody normal nothing
number obvious often oldest olive onto opposite ordinary parrot past peach pebble people perfect perhaps
person phone picked player plenty plot porcelain possible potato pretty price prices pricey probably proper
puppet push quick quickly quiet quite radio random rank rare rarer rarest rather ready reason recent recipe
regular remember reputation retro same save says seem seems seesaw selling send separate several shall
shared sheep shown shows similar since size sized slide slow smaller smallest someone sometimes somewhere
soon sorta special spoon squid start stay strange styled such suitable sunflower super surely taken talk
taller tallest tarot television thank thanks them theme themed themselves they think thinner third thirty
though thought through today together told tonight took total toward towards transmog tried trying twelve
twenty twice unique unless until unusual upon useful using usual usually view violin wait wallpaper wants
week weird went western whale whatever whether while whole whose width wish wishlist woman women wonder
wonderful worse worst wrong year years yesterday zodiac ]],
    nots = " not no non without except excluding minus isnt arent doesnt dont ",
    ors  = " or nor ",
}
