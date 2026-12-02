"""Which Z-Anatomy structures go into the figure, and which of Bruut's 18
muscle groups each one belongs to. Shared by 02_render.py (Blender) and
03_post.py (numpy/PIL), so keep it plain Python with no imports.

Names are Z-Anatomy object names without the side suffix (".l"/".r").
Anything rendered that is not listed in GROUPS is part of the neutral
figure: it is drawn, but never tinted and never hit-tested.
"""

# Order is the group index used in the hit-test bitmap (0 = no group), and
# matches `Muscle.allCases` in ios/GymMaxx/Model/MuscleActivity.swift.
GROUP_ORDER = [
    "chest", "frontdelts", "sidedelts", "reardelts", "biceps", "triceps",
    "forearms", "abs", "obliques", "traps", "lats", "upperback", "lowerback",
    "glutes", "adductors", "quads", "hamstrings", "calves",
]

GROUPS = {
    "chest": [
        "Clavicular head of pectoralis major muscle",
        "Sternocostal head of pectoralis major muscle",
        "(Abdominal part of pectoralis major muscle)",
        "Pectoralis minor muscle",  # deep, never visible
    ],
    "frontdelts": ["Clavicular part of deltoid muscle"],
    "sidedelts": ["Acromial part of deltoid muscle"],
    "reardelts": ["Scapular spinal part of deltoid muscle"],
    "biceps": [
        "Long head of biceps brachii", "Short head of biceps brachii",
        "Brachialis muscle", "Coracobrachialis muscle",
    ],
    "triceps": [
        "Long head of triceps brachii", "Lateral head of triceps brachii",
        "Medial head of triceps brachii", "Anconeus muscle",
    ],
    "forearms": [
        "Brachioradialis muscle", "Extensor carpi radialis longus",
        "Extensor carpi radialis brevis", "Extensor digitorum",
        "Extensor digiti minimi", "Humeral head of extensor carpi ulnaris",
        "Ulnar head of extensor carpi ulnaris", "Abductor pollicis longus",
        "Extensor pollicis brevis", "Extensor pollicis longus",
        "Extensor indicis", "Flexor carpi radialis", "Palmaris longus muscle",
        "Humeral head of flexor carpi ulnaris",
        "Ulnar head of flexor carpi ulnaris",
        "Humero-ulnar head of flexor digitorum superficialis",
        "Radial head of flexor digitorum superficialis",
        "Flexor digitorum profundus", "Flexor pollicis longus",
        "Superficial head of pronator teres", "Deep head of pronator teres",
        "Pronator quadratus", "Supinator",
    ],
    "abs": ["Rectus abdominis muscle", "Pyramidalis muscle"],
    # Serratus anterior sits between the lats and the external oblique on
    # the side of the ribs; the vector map already drew it as obliques.
    "obliques": [
        "External abdominal oblique muscle", "Internal abdominal oblique muscle",
        "Serratus anterior muscle",
    ],
    "traps": ["Descending part of trapezius muscle", "Levator scapulae"],
    # "Mid back": middle and lower trapezius, rhomboids and the rotator cuff
    # on the shoulder blade (as the vector map's back-midtrap/back-scapula).
    "upperback": [
        "Transverse part of trapezius muscle", "Ascending part of trapezius muscle",
        "Rhomboid major muscle", "Rhomboid minor muscle",
        "Infraspinatus muscle", "Teres minor muscle", "Supraspinatus muscle",
        "Serratus posterior superior muscle",
    ],
    "lats": ["Latissimus dorsi muscle", "Teres major muscle"],
    "lowerback": [
        "Iliocostalis lumborum muscle", "Iliocostalis thoracis muscle",
        "Longissimus thoracis muscle", "Spinalis thoracis muscle",
        "Multifidus lumborum muscle", "Multifidus thoracis muscle",
        "Quadratus lumborum muscle", "Serratus posterior inferior muscle",
        "Semispinalis thoracis muscle",
    ],
    "glutes": [
        "Gluteus maximus muscle", "Gluteus medius muscle", "Gluteus minimus muscle",
        "Tensor fasciae latae", "Piriformis muscle",
    ],
    "adductors": [
        "Adductor longus", "Adductor brevis", "Adductor magnus",
        "(Adductor minimus)", "Gracilis muscle", "Pectineus muscle",
    ],
    "quads": [
        "Rectus femoris muscle", "Vastus lateralis muscle", "Vastus medialis muscle",
        "Vastus intermedius muscle", "Sartorius muscle",
    ],
    "hamstrings": [
        "Long head of biceps femoris", "Short head of biceps femoris",
        "Semitendinosus muscle", "Semimembranosus muscle",
    ],
    # Calf raises train the gastrocnemius and soleus only; the shin muscles
    # (tibialis anterior, fibularis, toe extensors) stay neutral.
    "calves": [
        "Medial head of gastrocnemius", "Lateral head of gastrocnemius",
        "Soleus muscle", "Plantaris muscle",
    ],
}

NAME_TO_GROUP = {n: g for g, names in GROUPS.items() for n in names}

# Muscular-system structures we leave out of the figure entirely: sheets of
# fascia that would wrap the muscles like cling film, and the platysma, a
# skin muscle that hides the neck.
DROP_MATS = {"Fascia", "Articular capsule", "Bursa", "Text"}
DROP_NAMES = {
    "Platysma", "Epicranial aponeurosis", "Investing abdominal fascia",
    "Superficial investing cervical fascia",
}

# Skin patches ("9: Regions of human body") used to finish the head, hands
# and feet. Everything else of the skin is left out so the muscles show.
SKIN_HEAD = {
    "Frontal region", "Parietal region", "Occipital region", "Temporal region",
    "Orbital region", "Nasal region", "Oral region", "Buccal region",
    "Infra-orbital region", "Zygomatic region", "Mental region",
    "Parotideomasseteric region", "Mastoid region", "Auricular region",
    "Eyebrow", "Philtrum", "Nasolabial sulcus", "Labial commissure",
    "Mentolabial sulcus", "Angle of mouth", "Tubercle of upper lip",
    "Submental triangle", "Submandibular triangle", "Eyelashes",
    # the ear
    "Helix", "Antihelix", "Antitragus", "Tragus", "Apex of auricle",
    "Anterior notch of auricle", "Auricular tubercle", "Cavity of concha",
    "Concha of auricle", "Crura of antihelix", "Cymba conchae",
    "Eminentia conchae", "Eminentia fossae triangularis", "Eminentia scaphae",
    "Fossa antihelica", "Intertragic incisure", "Lobule of auricle", "Scapha",
    "Triangular fossa", "Posterior auricular groove",
}
HAIR = {"Hairs of head", "Hairs of eyebrow"}
SKIN_HAND = {
    "Dorsum of hand", "Palm", "Dorsal surfaces of digits of hand",
    "Palmar surfaces of digits of hand", "Nail plate", "Perionyx",
    "Anterior region of wrist", "Posterior region of wrist",
}
SKIN_FOOT = {
    "Dorsum of foot", "Sole", "Heel region", "Dorsal surfaces of digits of foot",
    "Plantar surfaces of digits of foot", "Nail plate (foot)", "Perionyx (foot)",
    "Lateral border of foot", "Medial border of foot", "Hallucial eminence",
    "Metatarsal region", "Lateral part of longitudinal arch of foot",
    "Medial part of longitudinal arch of foot", "Distal transverse arch of foot",
    "Proximal transverse arch of foot", "Anterior region of ankle",
    "Lateral malleolus", "Medial malleolus", "Lateral retromalleolar region",
    "Medial retromalleolar region",
}
EYES = {"Sclera", "Iris", "Cornea"}

# Fibre direction for the striation, per muscle (left side; the right side
# is mirrored). Default is the long axis of the muscle as seen from the
# front. ("fan", u, v) makes the fibres converge on a point given in the
# muscle's own front-view bounding box (u: 0 medial .. 1 lateral, v: 0 low
# .. 1 high). ("dir", dx, dz) fixes a direction (dx > 0 = lateral).
FIBRES = {
    "Clavicular head of pectoralis major muscle": ("fan", 1.0, 0.45),
    "Sternocostal head of pectoralis major muscle": ("fan", 1.0, 0.75),
    "(Abdominal part of pectoralis major muscle)": ("fan", 1.0, 1.0),
    "Clavicular part of deltoid muscle": ("fan", 0.85, 0.0),
    "Acromial part of deltoid muscle": ("fan", 0.6, 0.0),
    "Scapular spinal part of deltoid muscle": ("fan", 0.9, 0.0),
    "Latissimus dorsi muscle": ("fan", 1.0, 1.0),
    "Gluteus medius muscle": ("fan", 0.9, 0.0),
    "Gluteus minimus muscle": ("fan", 0.9, 0.0),
    "Gluteus maximus muscle": ("dir", 1.0, -0.75),
    "External abdominal oblique muscle": ("dir", -0.8, -1.0),
    "Internal abdominal oblique muscle": ("dir", 0.8, 1.0),
    "Serratus anterior muscle": ("dir", 1.0, 0.55),
    "Descending part of trapezius muscle": ("fan", 1.0, 0.25),
    "Transverse part of trapezius muscle": ("dir", 1.0, 0.0),
    "Ascending part of trapezius muscle": ("fan", 1.0, 1.0),
    "Infraspinatus muscle": ("fan", 1.0, 0.8),
    "Teres major muscle": ("dir", 1.0, 0.7),
    "Teres minor muscle": ("dir", 1.0, 0.7),
    "Rhomboid major muscle": ("dir", 1.0, 0.6),
    "Rhomboid minor muscle": ("dir", 1.0, 0.6),
    "Rectus abdominis muscle": ("dir", 0.0, 1.0),
    "Temporalis muscle": ("fan", 0.6, 0.0),
}

# Extra thickness (metres, along the normals) so the figure reads athletic
# rather than average, and the bellies overlap into clear creases.
INFLATE = {
    "chest": 0.006, "frontdelts": 0.007, "sidedelts": 0.008, "reardelts": 0.006,
    "biceps": 0.005, "triceps": 0.005, "forearms": 0.002, "abs": 0.003,
    "obliques": 0.002, "traps": 0.005, "lats": 0.003, "upperback": 0.003,
    "lowerback": 0.003, "glutes": 0.004, "adductors": 0.002, "quads": 0.005,
    "hamstrings": 0.004, "calves": 0.005,
}
