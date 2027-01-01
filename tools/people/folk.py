"""Who lives in Hollow Creek and Cinder Gap, and what they look like: shapes for mh.py, clothes for outfits.py.
Nobody is modelled on a real person."""
import mh

Y = mh.years
SUIT5, SUIT3, SUIT2, SUIT1, WORK, SKIRT = 'male_casualsuit05', 'male_casualsuit03', 'male_casualsuit02', 'male_casualsuit01', 'male_worksuit01', 'female_elegantsuit01'


def P(gender, age, skin, hair, hcol, wear, dye, brow, eye, shoes='shoes03', **k):
    body = dict(gender=gender, age=Y(age), muscle=k.pop('muscle', .5), weight=k.pop('weight', .5), height=k.pop('height', .5), race=k.pop('race', None), tweaks=k.pop('tweaks', {}))
    return dict(body=body, skin=skin, hair=hair, hcol=hcol, wear=wear, dye=dye, brow=brow, eye=eye, shoes=shoes, age=age, **k)


DENIM_DARK, DENIM = ('tint', '#33405a', .8), 'keep'
FOLK = {
    'sheriff': P(0, 51, 'middleage_caucasian_female', 'ponytail01', '#54443a', SUIT5, dict(coat=('plain', '#8a6f48'), top=('plain', '#b9a57c'), legs=('tint', '#3d3227', .92)), 'eyebrow006', 'brown', 'shoes02',
                 muscle=.62, weight=.5, height=.6, tweaks={'cheek/cheek-bones-incr': .45, 'chin/chin-prominent-incr': .2, 'nose/nose-hump-incr': .25}, hat='sheriff', badge=True, tan=.35),
    'mae': P(0, 62, 'old_caucasian_female', 'ponytail01', '#b9b2a8', SKIRT, dict(top=('check', '#e9ddc6', '#b2606a'), skirt=('plain', '#6d3f46')), 'eyebrow010', 'lightblue',
             weight=.68, tweaks={'cheek/cheek-volume-incr': .5, 'mouth/mouth-angles-up': .6}),
    'hank': P(1, 47, 'middleage_caucasian_male', 'short02', '#2f2015', SUIT3, dict(top=('plaid', '#7e1712', '#1a1210', '#caa04a'), legs=DENIM), 'eyebrow009', 'brownlight', 'shoes02',
              muscle=.66, weight=.74, height=.55, tweaks={'nose/nose-width1-incr': .3, 'head/head-square': .35}, beard='#2f2015', beard_len=1.0, hat='cap', cap='#8f1d14', tan=.3),
    'silas': P(1, 73, 'old_caucasian_male', 'short01', '#a9a49c', SUIT5, dict(coat=('leather', '#4a311d'), top=('knit', '#6e675c'), legs=('tint', '#3a3226', .95)), 'eyebrow012', 'grey', 'shoes02',
               muscle=.42, weight=.36, height=.5, tweaks={'nose/nose-hump-incr': .5, 'cheek/cheek-volume-decr': .4}, beard='#b9b4ab', beard_len=1.6, hat='fur', tan=.5),
    'jo': P(0, 34, 'young_caucasian_female', 'ponytail01', '#17100c', SUIT1, dict(top=('plain', '#24314f'), legs=('tint', '#1d2434', .95), shoe='keep'), 'eyebrow002', 'brown', 'shoes03',
            muscle=.62, weight=.46, race={'caucasian': .5, 'african': .2, 'asian': .3}, tan=.75, hat='cap', cap='#1d2740'),
    'earl': P(1, 56, 'middleage_caucasian_male', 'short02', '#6b3a1c', SUIT5, dict(coat=('plain', '#c4581a'), top=('plaid', '#3b4a2c', '#17190f', '#8c8450'), legs=DENIM), 'eyebrow009', 'green', 'shoes02',
              muscle=.55, weight=.62, height=.62, tweaks={'nose/nose-scale-horiz-incr': .3}, beard='#74401f', beard_len=.8, hat='cap', cap='#c4581a', tan=.3),
    'maya': P(0, 27, 'young_asian_female', 'braid01', '#15100d', SUIT5, dict(coat=('plain', '#a8641c'), top=('knit', '#d8d0c0'), legs=DENIM_DARK), 'eyebrow011', 'brown', 'shoes02',
              muscle=.55, weight=.45, race={'asian': .5, 'caucasian': .5}, tan=.4),
    'ben': P(1, 26, 'young_african_male', 'afro01', '#17120f', SUIT2, dict(top=('knit', '#2f6a50'), legs=DENIM_DARK), 'eyebrow012', 'brown', 'shoes02', muscle=.6, weight=.45, height=.6, race={'african': 1}),
    'leo': P(1, 24, 'young_caucasian_male2', 'short04', '#5a3c22', SUIT2, dict(top=('plain', '#5b4684'), legs=DENIM), 'eyebrow001', 'bluegreen', 'shoes05', muscle=.42, weight=.38, height=.58),
    'ruth': P(0, 58, 'middleage_caucasian_female', 'ponytail01', '#8c7a68', SKIRT, dict(top=('check', '#dfe4ea', '#5d7da0'), skirt=('plain', '#4a3a2c')), 'eyebrow006', 'blue', weight=.56, tweaks={'cheek/cheek-bones-incr': .3}, tan=.3),
    'dell': P(1, 61, 'old_caucasian_male', 'short01', '#8a8278', WORK, dict(top=('knit', '#8c2f22'), legs=('tint', '#40506e', .85)), 'eyebrow009', 'blue', 'shoes02', muscle=.6, weight=.58,
              beard='#8f877c', beard_len=.6, hat='cap', cap='#4c5a3a', tan=.6),
    'nell': P(0, 84, 'old_caucasian_female', 'ponytail01', '#dcd8d0', SKIRT, dict(top=('plain', '#2a242b'), skirt=('plain', '#1c191d')), 'eyebrow010', 'grey', muscle=.3, weight=.4, height=.35,
              tweaks={'nose/nose-hump-incr': .6, 'cheek/cheek-volume-decr': .3, 'mouth/mouth-angles-up': .3}, granny=True),
    'opal': P(0, 66, 'old_caucasian_female', 'ponytail01', '#c4beb2', SUIT1, dict(top=('plain', '#7c7048'), legs=('tint', '#4d452f', .95), shoe='keep'), 'eyebrow010', 'green', 'shoes02', muscle=.55, weight=.44, tan=.6),
    'wade': P(1, 45, 'middleage_caucasian_male', 'short02', '#3f2a19', SUIT3, dict(top=('plaid', '#2f4a34', '#14160f', '#a08a4c'), legs=('tint', '#4b4434', .8)), 'eyebrow001', 'brownlight', 'shoes02', muscle=.5, weight=.4,
              height=.52, tweaks={'cheek/cheek-volume-decr': .5}, beard='#46301d', beard_len=1.2, hat='cap', cap='#7a1c14', tan=.2),
    'danny': P(1, 9, 'young_caucasian_male', 'short02', '#7a5230', SUIT2, dict(top=('stripe', '#c8742a', '#e8c878'), legs=DENIM), 'eyebrow010', 'blue', 'shoes05', muscle=.45, weight=.45),
    # Cinder Gap's own people, home again once the Snallygaster is dead
    'ida': P(0, 54, 'middleage_caucasian_female', 'ponytail01', '#8c7a68', SKIRT, dict(top=('check', '#d8e2d4', '#4d7a66'), skirt=('check', '#cdbf9c', '#7a5a3a')), 'eyebrow006', 'green', weight=.6, height=.48,
             tweaks={'cheek/cheek-volume-incr': .3, 'mouth/mouth-angles-up': .5}, tan=.25),
    'amos': P(1, 74, 'old_caucasian_male', 'short01', '#c9c4ba', WORK, dict(top=('plaid', '#5a2420', '#1b1412', '#b79a5a'), legs=('tint', '#39435a', .85)), 'eyebrow012', 'grey', 'shoes02', muscle=.45, weight=.44, height=.46,
              tweaks={'nose/nose-hump-incr': .35, 'cheek/cheek-volume-decr': .35}, beard='#cfcac0', beard_len=1.0, hat='cap', cap='#2e2b28', tan=.3),
    'cora': P(0, 32, 'young_african_female', 'afro01', '#1a120e', SUIT5, dict(coat=('plain', '#8c2f3c'), top=('knit', '#e4d9c2'), legs=('tint', '#3a3550', .9)), 'eyebrow012', 'brown', 'shoes02', muscle=.48, weight=.46, height=.58,
              race={'african': 1}, tweaks={'mouth/mouth-angles-up': .5}),
    'boone': P(1, 58, 'middleage_african_male', 'short01', '#8a8580', SUIT5, dict(coat=('plain', '#22242a'), top=('plain', '#d8d4c8'), legs=('tint', '#23242a', .95)), 'eyebrow009', 'brown', 'shoes02', muscle=.55, weight=.6, height=.62,
               race={'african': 1}, beard='#8f8a84', beard_len=.5),
    'junie': P(0, 8, 'young_caucasian_female', 'braid01', '#a8702e', SUIT2, dict(top=('stripe', '#d9b23c', '#f0e6c8'), legs=DENIM), 'eyebrow010', 'bluegreen', 'shoes05', muscle=.42, weight=.44),
    'clay': P(1, 41, 'middleage_caucasian_male', 'short04', '#2c2019', SUIT5, dict(coat=('plain', '#4d5a34'), top=('plaid', '#a5521c', '#1c1510', '#d8b25a'), legs=('tint', '#4a4030', .9)), 'eyebrow001', 'bluegreen', 'shoes02',
              muscle=.7, weight=.55, height=.66, tweaks={'chin/chin-prominent-incr': .3, 'head/head-square': .3}, beard='#33251b', beard_len=.7, hat='cap', cap='#b8551a', tan=.5),
    # you and your friends: four faces, the coat dyed by what you wear
    'you0': P(1, 31, 'young_caucasian_male', 'short02', '#3a2718', SUIT5, dict(coat=('armor',), top=('knit', '#55504a'), legs=DENIM), 'eyebrow001', 'brown', 'shoes02', muscle=.6, weight=.48, height=.55, hat='beanie', stubble=.5),
    'you1': P(0, 29, 'young_caucasian_female', 'ponytail01', '#5b3a20', SUIT5, dict(coat=('armor',), top=('knit', '#55504a'), legs=DENIM), 'eyebrow006', 'green', 'shoes02', muscle=.58, weight=.46, height=.6, hat='beanie'),
    'you2': P(1, 33, 'young_african_male', 'short01', '#15110e', SUIT5, dict(coat=('armor',), top=('knit', '#55504a'), legs=DENIM), 'eyebrow012', 'brown', 'shoes02', muscle=.62, weight=.5, height=.55, race={'african': 1}, hat='beanie'),
    'you3': P(0, 30, 'young_asian_female', 'ponytail01', '#14100d', SUIT5, dict(coat=('armor',), top=('knit', '#55504a'), legs=DENIM), 'eyebrow011', 'brown', 'shoes02', muscle=.56, weight=.45, height=.6, race={'asian': 1}, hat='beanie'),
}
