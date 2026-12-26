// Idées de repas simples et riches en protéines. Quantités et valeurs pour UNE portion de base.
// Les macros sont la somme des ingrédients ; kcal = 4 × protéines + 4 × glucides + 9 × lipides.
export const MEALS = [
  { id: 'omelette_epinards', name: { fr: "Omelette aux épinards et pain complet", en: "Spinach omelette with whole-grain bread" },
    slots: ['breakfast'], minutes: 10, veg: true,
    kcal: 425, protein: 27, carbs: 28, fat: 23,
    ingredients: [
      { name: { fr: "Œufs", en: "Eggs" }, qty: 3, unit: 'pc', aisle: 'protein' },
      { name: { fr: "Épinards frais", en: "Fresh spinach" }, qty: 60, unit: 'g', aisle: 'produce' },
      { name: { fr: "Pain complet", en: "Whole-grain bread" }, qty: 60, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 1, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Fais tomber les épinards 1 minute dans une poêle huilée.",
        "Verse les œufs battus, sale, poivre et laisse prendre à feu moyen.",
        "Plie l'omelette et sers avec le pain grillé."],
      en: ["Wilt the spinach for 1 minute in an oiled pan.",
        "Pour in the beaten eggs, season and let them set over medium heat.",
        "Fold the omelette and serve with the toasted bread."] } },

  { id: 'porridge_banane', name: { fr: "Porridge banane, skyr et beurre de cacahuète", en: "Banana porridge with skyr and peanut butter" },
    slots: ['breakfast'], minutes: 8, veg: true,
    kcal: 590, protein: 31, carbs: 78, fat: 17,
    ingredients: [
      { name: { fr: "Flocons d'avoine", en: "Rolled oats" }, qty: 60, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Lait demi-écrémé", en: "Semi-skimmed milk" }, qty: 250, unit: 'ml', aisle: 'dairy' },
      { name: { fr: "Bananes", en: "Bananas" }, qty: 1, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Skyr nature", en: "Plain skyr" }, qty: 100, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Beurre de cacahuète", en: "Peanut butter" }, qty: 1, unit: 'cs', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Fais chauffer les flocons d'avoine dans le lait 3 à 4 minutes en remuant.",
        "Verse dans un bol et ajoute le skyr.",
        "Dépose la banane en rondelles et le beurre de cacahuète."],
      en: ["Simmer the oats in the milk for 3 to 4 minutes, stirring.",
        "Pour into a bowl and add the skyr.",
        "Top with the sliced banana and peanut butter."] } },

  { id: 'bol_skyr_muesli', name: { fr: "Bol de skyr, muesli et fruits rouges", en: "Skyr bowl with muesli and berries" },
    slots: ['breakfast', 'snack'], minutes: 5, veg: true,
    kcal: 385, protein: 31, carbs: 54, fat: 5,
    ingredients: [
      { name: { fr: "Skyr nature", en: "Plain skyr" }, qty: 250, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Muesli sans sucre ajouté", en: "No-added-sugar muesli" }, qty: 50, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Fruits rouges surgelés", en: "Frozen mixed berries" }, qty: 100, unit: 'g', aisle: 'frozen' },
      { name: { fr: "Miel", en: "Honey" }, qty: 1, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Laisse décongeler les fruits rouges quelques minutes, ou passe-les 30 secondes au micro-ondes.",
        "Verse le skyr dans un bol, ajoute le muesli et les fruits.",
        "Termine par le miel."],
      en: ["Let the berries thaw for a few minutes, or microwave them for 30 seconds.",
        "Spoon the skyr into a bowl and add the muesli and berries.",
        "Finish with the honey."] } },

  { id: 'tartines_avocat_oeufs', name: { fr: "Tartines avocat et œufs", en: "Avocado and egg toast" },
    slots: ['breakfast'], minutes: 10, veg: true,
    kcal: 530, protein: 28, carbs: 39, fat: 29,
    ingredients: [
      { name: { fr: "Pain complet", en: "Whole-grain bread" }, qty: 80, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Avocat", en: "Avocado" }, qty: 0.5, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Œufs", en: "Eggs" }, qty: 3, unit: 'pc', aisle: 'protein' }
    ],
    steps: {
      fr: ["Cuis les œufs au plat, brouillés ou mollets, selon ton goût.",
        "Grille le pain et écrase l'avocat dessus à la fourchette.",
        "Pose les œufs sur les tartines, sale et poivre."],
      en: ["Cook the eggs fried, scrambled or soft-boiled, as you like.",
        "Toast the bread and mash the avocado on top with a fork.",
        "Place the eggs on the toast and season."] } },

  { id: 'pancakes_avoine', name: { fr: "Pancakes avoine et banane", en: "Oat and banana pancakes" },
    slots: ['breakfast'], minutes: 15, veg: true,
    kcal: 605, protein: 31, carbs: 66, fat: 24,
    ingredients: [
      { name: { fr: "Flocons d'avoine", en: "Rolled oats" }, qty: 50, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Œufs", en: "Eggs" }, qty: 2, unit: 'pc', aisle: 'protein' },
      { name: { fr: "Bananes", en: "Bananas" }, qty: 1, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Fromage blanc", en: "Fromage blanc" }, qty: 150, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 1, unit: 'cc', aisle: 'grocery' },
      { name: { fr: "Miel", en: "Honey" }, qty: 1, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Mixe les flocons d'avoine, les œufs, la banane et un tiers du fromage blanc.",
        "Cuis de petites louches de pâte 2 minutes par face dans une poêle huilée.",
        "Sers avec le reste du fromage blanc et le miel."],
      en: ["Blend the oats, eggs, banana and a third of the fromage blanc.",
        "Cook small ladles of batter for 2 minutes per side in an oiled pan.",
        "Serve with the rest of the fromage blanc and the honey."] } },

  { id: 'avoine_veille', name: { fr: "Avoine de la veille aux graines de chia", en: "Overnight oats with chia seeds" },
    slots: ['breakfast', 'snack'], minutes: 5, veg: true,
    kcal: 435, protein: 31, carbs: 53, fat: 11,
    ingredients: [
      { name: { fr: "Flocons d'avoine", en: "Rolled oats" }, qty: 50, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Lait demi-écrémé", en: "Semi-skimmed milk" }, qty: 200, unit: 'ml', aisle: 'dairy' },
      { name: { fr: "Skyr nature", en: "Plain skyr" }, qty: 150, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Graines de chia", en: "Chia seeds" }, qty: 1, unit: 'cs', aisle: 'grocery' },
      { name: { fr: "Fruits rouges surgelés", en: "Frozen mixed berries" }, qty: 80, unit: 'g', aisle: 'frozen' }
    ],
    steps: {
      fr: ["La veille, mélange les flocons d'avoine, le lait, le skyr et les graines de chia dans un bocal.",
        "Ajoute les fruits rouges, ferme et place au réfrigérateur pour la nuit.",
        "Remue le matin et mange froid."],
      en: ["The night before, mix the oats, milk, skyr and chia seeds in a jar.",
        "Add the berries, close and refrigerate overnight.",
        "Stir in the morning and eat cold."] } },

  { id: 'oeufs_brouilles_jambon', name: { fr: "Œufs brouillés, jambon et pain complet", en: "Scrambled eggs with ham and whole-grain bread" },
    slots: ['breakfast'], minutes: 8, veg: false,
    kcal: 480, protein: 42, carbs: 31, fat: 21,
    ingredients: [
      { name: { fr: "Œufs", en: "Eggs" }, qty: 3, unit: 'pc', aisle: 'protein' },
      { name: { fr: "Jambon blanc (tranches)", en: "Cooked ham (slices)" }, qty: 2, unit: 'pc', aisle: 'protein' },
      { name: { fr: "Pain complet", en: "Whole-grain bread" }, qty: 60, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Tomates cerises", en: "Cherry tomatoes" }, qty: 100, unit: 'g', aisle: 'produce' }
    ],
    steps: {
      fr: ["Bats les œufs et cuis-les à feu doux dans une poêle antiadhésive en remuant sans arrêt.",
        "Retire du feu quand ils sont encore crémeux, sale et poivre.",
        "Sers avec le jambon, le pain grillé et les tomates cerises."],
      en: ["Beat the eggs and cook them over low heat in a non-stick pan, stirring constantly.",
        "Take off the heat while still creamy and season.",
        "Serve with the ham, toasted bread and cherry tomatoes."] } },

  { id: 'smoothie_banane_skyr', name: { fr: "Smoothie banane, avoine et skyr", en: "Banana, oat and skyr smoothie" },
    slots: ['breakfast', 'snack'], minutes: 5, veg: true,
    kcal: 520, protein: 36, carbs: 62, fat: 14,
    ingredients: [
      { name: { fr: "Bananes", en: "Bananas" }, qty: 1, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Skyr nature", en: "Plain skyr" }, qty: 200, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Lait demi-écrémé", en: "Semi-skimmed milk" }, qty: 200, unit: 'ml', aisle: 'dairy' },
      { name: { fr: "Flocons d'avoine", en: "Rolled oats" }, qty: 30, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Beurre de cacahuète", en: "Peanut butter" }, qty: 1, unit: 'cs', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Mets tous les ingrédients dans le blender.",
        "Mixe 30 à 40 secondes jusqu'à obtenir une texture lisse.",
        "Ajoute un peu d'eau si c'est trop épais, et bois sans attendre."],
      en: ["Put all the ingredients in the blender.",
        "Blend for 30 to 40 seconds until smooth.",
        "Add a little water if it is too thick, and drink right away."] } },

  { id: 'poulet_riz_brocoli', name: { fr: "Poulet, riz basmati et brocoli", en: "Chicken, basmati rice and broccoli" },
    slots: ['lunch', 'dinner'], minutes: 20, veg: false,
    kcal: 560, protein: 45, carbs: 68, fat: 12,
    ingredients: [
      { name: { fr: "Blanc de poulet", en: "Chicken breast" }, qty: 140, unit: 'g', aisle: 'protein' },
      { name: { fr: "Riz basmati", en: "Basmati rice" }, qty: 80, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Brocoli", en: "Broccoli" }, qty: 200, unit: 'g', aisle: 'produce' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Cuis le riz selon le paquet et le brocoli 5 minutes à la vapeur ou à l'eau bouillante.",
        "Coupe le poulet en lamelles et fais-le dorer 6 à 8 minutes dans la moitié de l'huile.",
        "Assemble, arrose du reste d'huile, sale, poivre et ajoute les épices de ton choix."],
      en: ["Cook the rice as directed and steam or boil the broccoli for 5 minutes.",
        "Slice the chicken and brown it for 6 to 8 minutes in half the oil.",
        "Plate everything, drizzle with the remaining oil, season and add spices of your choice."] } },

  { id: 'saumon_patate_douce', name: { fr: "Saumon, patate douce et haricots verts", en: "Salmon, sweet potato and green beans" },
    slots: ['lunch', 'dinner'], minutes: 30, veg: false,
    kcal: 555, protein: 33, carbs: 56, fat: 22,
    ingredients: [
      { name: { fr: "Pavé de saumon", en: "Salmon fillet" }, qty: 130, unit: 'g', aisle: 'protein' },
      { name: { fr: "Patate douce", en: "Sweet potato" }, qty: 250, unit: 'g', aisle: 'produce' },
      { name: { fr: "Haricots verts surgelés", en: "Frozen green beans" }, qty: 150, unit: 'g', aisle: 'frozen' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 1, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Coupe la patate douce en cubes, mélange avec l'huile et enfourne 25 minutes à 200 °C.",
        "Ajoute le pavé de saumon sur la plaque pour les 12 dernières minutes.",
        "Cuis les haricots verts 6 minutes à l'eau bouillante salée et sers le tout."],
      en: ["Dice the sweet potato, toss with the oil and roast for 25 minutes at 200 °C.",
        "Add the salmon fillet to the tray for the last 12 minutes.",
        "Boil the green beans for 6 minutes in salted water and serve everything together."] } },

  { id: 'pates_thon_tomate', name: { fr: "Pâtes complètes au thon et à la tomate", en: "Whole-wheat pasta with tuna and tomato" },
    slots: ['lunch', 'dinner'], minutes: 15, veg: false,
    kcal: 565, protein: 41, carbs: 71, fat: 13,
    ingredients: [
      { name: { fr: "Pâtes complètes", en: "Whole-wheat pasta" }, qty: 90, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Thon au naturel", en: "Canned tuna in water" }, qty: 100, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Tomates concassées", en: "Canned chopped tomatoes" }, qty: 200, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Oignon", en: "Onion" }, qty: 0.5, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Cuis les pâtes selon le paquet.",
        "Fais revenir l'oignon émincé dans l'huile, ajoute les tomates concassées et laisse mijoter 5 minutes.",
        "Ajoute le thon égoutté et les pâtes, mélange, sale et poivre."],
      en: ["Cook the pasta as directed.",
        "Soften the sliced onion in the oil, add the chopped tomatoes and simmer for 5 minutes.",
        "Add the drained tuna and the pasta, toss and season."] } },

  { id: 'chili_boeuf', name: { fr: "Chili express au bœuf", en: "Quick beef chili" },
    slots: ['lunch', 'dinner'], minutes: 25, veg: false,
    kcal: 590, protein: 44, carbs: 77, fat: 12,
    ingredients: [
      { name: { fr: "Steak haché 5 %", en: "Lean ground beef (5%)" }, qty: 125, unit: 'g', aisle: 'protein' },
      { name: { fr: "Haricots rouges en conserve", en: "Canned kidney beans" }, qty: 120, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Tomates concassées", en: "Canned chopped tomatoes" }, qty: 200, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Oignon", en: "Onion" }, qty: 0.5, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Riz basmati", en: "Basmati rice" }, qty: 60, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 1, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Lance la cuisson du riz.",
        "Fais revenir l'oignon et le bœuf émietté dans l'huile jusqu'à ce qu'il soit doré.",
        "Ajoute les tomates, les haricots rincés, du cumin et du paprika, puis laisse mijoter 10 minutes.",
        "Sers le chili sur le riz."],
      en: ["Start cooking the rice.",
        "Brown the onion and crumbled beef in the oil.",
        "Add the tomatoes, rinsed beans, cumin and paprika, then simmer for 10 minutes.",
        "Serve the chili over the rice."] } },

  { id: 'dahl_lentilles_corail', name: { fr: "Dahl de lentilles corail au lait de coco", en: "Red lentil dahl with coconut milk" },
    slots: ['lunch', 'dinner'], minutes: 25, veg: true,
    kcal: 655, protein: 31, carbs: 95, fat: 17,
    ingredients: [
      { name: { fr: "Lentilles corail", en: "Red lentils" }, qty: 80, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Lait de coco", en: "Coconut milk" }, qty: 80, unit: 'ml', aisle: 'grocery' },
      { name: { fr: "Tomates concassées", en: "Canned chopped tomatoes" }, qty: 200, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Épinards frais", en: "Fresh spinach" }, qty: 100, unit: 'g', aisle: 'produce' },
      { name: { fr: "Riz basmati", en: "Basmati rice" }, qty: 50, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Oignon", en: "Onion" }, qty: 0.5, unit: 'pc', aisle: 'produce' }
    ],
    steps: {
      fr: ["Lance la cuisson du riz.",
        "Fais suer l'oignon émincé avec du curry, puis ajoute les lentilles rincées, les tomates et un verre d'eau.",
        "Laisse mijoter 15 minutes, puis incorpore le lait de coco et les épinards 2 minutes avant la fin.",
        "Sale et sers avec le riz."],
      en: ["Start cooking the rice.",
        "Sweat the sliced onion with curry powder, then add the rinsed lentils, tomatoes and a glass of water.",
        "Simmer for 15 minutes, then stir in the coconut milk and spinach 2 minutes before the end.",
        "Season and serve with the rice."] } },

  { id: 'wok_tofu_nouilles', name: { fr: "Wok de tofu, légumes et nouilles", en: "Tofu, vegetable and noodle stir-fry" },
    slots: ['lunch', 'dinner'], minutes: 15, veg: true,
    kcal: 670, protein: 42, carbs: 69, fat: 25,
    ingredients: [
      { name: { fr: "Tofu ferme", en: "Firm tofu" }, qty: 180, unit: 'g', aisle: 'protein' },
      { name: { fr: "Légumes pour wok surgelés", en: "Frozen stir-fry vegetables" }, qty: 250, unit: 'g', aisle: 'frozen' },
      { name: { fr: "Nouilles de blé", en: "Wheat noodles" }, qty: 70, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Sauce soja", en: "Soy sauce" }, qty: 2, unit: 'cs', aisle: 'grocery' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Cuis les nouilles selon le paquet et égoutte-les.",
        "Fais dorer le tofu en cubes dans l'huile bien chaude, 5 minutes.",
        "Ajoute les légumes encore surgelés et fais sauter 5 minutes à feu vif.",
        "Incorpore les nouilles et la sauce soja, mélange 1 minute."],
      en: ["Cook the noodles as directed and drain.",
        "Brown the cubed tofu in hot oil for 5 minutes.",
        "Add the vegetables straight from frozen and stir-fry for 5 minutes over high heat.",
        "Add the noodles and soy sauce and toss for 1 minute."] } },

  { id: 'salade_quinoa_feta', name: { fr: "Salade de quinoa, pois chiches et feta", en: "Quinoa, chickpea and feta salad" },
    slots: ['lunch', 'dinner'], minutes: 20, veg: true,
    kcal: 655, protein: 28, carbs: 73, fat: 28,
    ingredients: [
      { name: { fr: "Quinoa", en: "Quinoa" }, qty: 70, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Pois chiches en conserve", en: "Canned chickpeas" }, qty: 120, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Feta", en: "Feta" }, qty: 50, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Tomates cerises", en: "Cherry tomatoes" }, qty: 150, unit: 'g', aisle: 'produce' },
      { name: { fr: "Concombre", en: "Cucumber" }, qty: 0.5, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' },
      { name: { fr: "Citron", en: "Lemon" }, qty: 0.5, unit: 'pc', aisle: 'produce' }
    ],
    steps: {
      fr: ["Rince le quinoa, cuis-le 12 minutes à l'eau bouillante salée, puis laisse-le refroidir.",
        "Coupe les tomates cerises et le concombre, rince les pois chiches.",
        "Mélange le tout, émiette la feta et assaisonne avec l'huile et le jus de citron."],
      en: ["Rinse the quinoa, boil it for 12 minutes in salted water, then let it cool.",
        "Chop the cherry tomatoes and cucumber, rinse the chickpeas.",
        "Toss everything, crumble the feta on top and dress with the oil and lemon juice."] } },

  { id: 'wraps_poulet', name: { fr: "Wraps au poulet et crudités", en: "Chicken and salad wraps" },
    slots: ['lunch', 'dinner'], minutes: 15, veg: false,
    kcal: 630, protein: 43, carbs: 69, fat: 20,
    ingredients: [
      { name: { fr: "Tortillas de blé", en: "Wheat tortillas" }, qty: 2, unit: 'pc', aisle: 'grocery' },
      { name: { fr: "Blanc de poulet", en: "Chicken breast" }, qty: 100, unit: 'g', aisle: 'protein' },
      { name: { fr: "Salade verte", en: "Lettuce" }, qty: 50, unit: 'g', aisle: 'produce' },
      { name: { fr: "Tomates cerises", en: "Cherry tomatoes" }, qty: 100, unit: 'g', aisle: 'produce' },
      { name: { fr: "Skyr nature", en: "Plain skyr" }, qty: 60, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Avocat", en: "Avocado" }, qty: 0.5, unit: 'pc', aisle: 'produce' }
    ],
    steps: {
      fr: ["Fais dorer le poulet en lamelles 6 à 8 minutes dans une poêle antiadhésive, avec du paprika.",
        "Tartine les tortillas de skyr salé et poivré.",
        "Garnis de salade, de tomates coupées, d'avocat en tranches et de poulet, puis roule serré."],
      en: ["Brown the sliced chicken for 6 to 8 minutes in a non-stick pan with paprika.",
        "Spread the tortillas with seasoned skyr.",
        "Fill with lettuce, chopped tomatoes, sliced avocado and chicken, then roll tightly."] } },

  { id: 'omelette_pommes_de_terre', name: { fr: "Omelette aux pommes de terre et salade", en: "Potato omelette with salad" },
    slots: ['lunch', 'dinner'], minutes: 25, veg: true,
    kcal: 610, protein: 31, carbs: 49, fat: 32,
    ingredients: [
      { name: { fr: "Œufs", en: "Eggs" }, qty: 3, unit: 'pc', aisle: 'protein' },
      { name: { fr: "Pommes de terre", en: "Potatoes" }, qty: 250, unit: 'g', aisle: 'produce' },
      { name: { fr: "Oignon", en: "Onion" }, qty: 0.5, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Emmental râpé", en: "Grated Emmental" }, qty: 20, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Salade verte", en: "Lettuce" }, qty: 60, unit: 'g', aisle: 'produce' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Coupe les pommes de terre en fines rondelles et fais-les dorer 12 minutes avec l'oignon dans l'huile.",
        "Verse les œufs battus et l'emmental, couvre et laisse prendre 5 minutes à feu doux.",
        "Sers avec la salade."],
      en: ["Slice the potatoes thinly and brown them for 12 minutes with the onion in the oil.",
        "Pour in the beaten eggs and Emmental, cover and let set for 5 minutes over low heat.",
        "Serve with the lettuce."] } },

  { id: 'cabillaud_semoule', name: { fr: "Cabillaud au citron, semoule et courgettes", en: "Lemon cod with couscous and zucchini" },
    slots: ['lunch', 'dinner'], minutes: 20, veg: false,
    kcal: 500, protein: 43, carbs: 55, fat: 12,
    ingredients: [
      { name: { fr: "Filet de cabillaud", en: "Cod fillet" }, qty: 180, unit: 'g', aisle: 'protein' },
      { name: { fr: "Semoule de blé", en: "Couscous" }, qty: 70, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Courgettes", en: "Zucchini" }, qty: 200, unit: 'g', aisle: 'produce' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' },
      { name: { fr: "Citron", en: "Lemon" }, qty: 0.5, unit: 'pc', aisle: 'produce' }
    ],
    steps: {
      fr: ["Fais sauter les courgettes en demi-rondelles 8 minutes dans la moitié de l'huile.",
        "Cuis le cabillaud 3 à 4 minutes par face dans le reste d'huile, puis arrose de jus de citron.",
        "Verse le même volume d'eau bouillante salée sur la semoule, couvre 5 minutes et égraine."],
      en: ["Sauté the zucchini half-moons for 8 minutes in half the oil.",
        "Cook the cod for 3 to 4 minutes per side in the remaining oil, then squeeze the lemon over it.",
        "Pour the same volume of salted boiling water over the couscous, cover for 5 minutes and fluff."] } },

  { id: 'dinde_pates_champignons', name: { fr: "Dinde, pâtes complètes et champignons", en: "Turkey, whole-wheat pasta and mushrooms" },
    slots: ['lunch', 'dinner'], minutes: 20, veg: false,
    kcal: 465, protein: 44, carbs: 50, fat: 10,
    ingredients: [
      { name: { fr: "Escalope de dinde", en: "Turkey cutlet" }, qty: 110, unit: 'g', aisle: 'protein' },
      { name: { fr: "Pâtes complètes", en: "Whole-wheat pasta" }, qty: 70, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Champignons de Paris", en: "Button mushrooms" }, qty: 150, unit: 'g', aisle: 'produce' },
      { name: { fr: "Fromage blanc", en: "Fromage blanc" }, qty: 60, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 1, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Cuis les pâtes selon le paquet.",
        "Fais dorer la dinde en lamelles dans l'huile, puis ajoute les champignons émincés 5 minutes.",
        "Hors du feu, incorpore le fromage blanc, sale, poivre et mélange avec les pâtes."],
      en: ["Cook the pasta as directed.",
        "Brown the sliced turkey in the oil, then add the sliced mushrooms for 5 minutes.",
        "Off the heat, stir in the fromage blanc, season and toss with the pasta."] } },

  { id: 'bol_saumon_riz', name: { fr: "Bol de riz au saumon, avocat et edamame", en: "Salmon rice bowl with avocado and edamame" },
    slots: ['lunch', 'dinner'], minutes: 20, veg: false,
    kcal: 665, protein: 38, carbs: 65, fat: 28,
    ingredients: [
      { name: { fr: "Pavé de saumon", en: "Salmon fillet" }, qty: 110, unit: 'g', aisle: 'protein' },
      { name: { fr: "Riz basmati", en: "Basmati rice" }, qty: 70, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Avocat", en: "Avocado" }, qty: 0.5, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Edamame surgelés", en: "Frozen shelled edamame" }, qty: 60, unit: 'g', aisle: 'frozen' },
      { name: { fr: "Concombre", en: "Cucumber" }, qty: 0.5, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Sauce soja", en: "Soy sauce" }, qty: 1, unit: 'cs', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Cuis le riz, et les edamame 3 minutes à l'eau bouillante.",
        "Poêle le saumon 3 minutes par face, puis émiette-le grossièrement.",
        "Dresse le riz dans un bol avec le saumon, l'avocat, le concombre en dés et les edamame.",
        "Arrose de sauce soja."],
      en: ["Cook the rice, and boil the edamame for 3 minutes.",
        "Pan-fry the salmon for 3 minutes per side, then flake it roughly.",
        "Arrange the rice in a bowl with the salmon, avocado, diced cucumber and edamame.",
        "Drizzle with the soy sauce."] } },

  { id: 'salade_lentilles_oeufs', name: { fr: "Salade de lentilles, œufs durs et feta", en: "Lentil salad with boiled eggs and feta" },
    slots: ['lunch', 'dinner'], minutes: 12, veg: true,
    kcal: 570, protein: 38, carbs: 37, fat: 30,
    ingredients: [
      { name: { fr: "Lentilles vertes cuites", en: "Cooked green lentils" }, qty: 200, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Œufs", en: "Eggs" }, qty: 2, unit: 'pc', aisle: 'protein' },
      { name: { fr: "Feta", en: "Feta" }, qty: 40, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Tomates cerises", en: "Cherry tomatoes" }, qty: 100, unit: 'g', aisle: 'produce' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Cuis les œufs 9 minutes à l'eau bouillante, puis écale-les sous l'eau froide.",
        "Mélange les lentilles égouttées, les tomates cerises coupées et la feta émiettée.",
        "Ajoute l'huile, un trait de vinaigre, sale, poivre et pose les œufs coupés en quartiers."],
      en: ["Boil the eggs for 9 minutes, then peel them under cold water.",
        "Combine the drained lentils, halved cherry tomatoes and crumbled feta.",
        "Add the oil, a splash of vinegar, season and top with the quartered eggs."] } },

  { id: 'poelee_boeuf_pommes_de_terre', name: { fr: "Poêlée de bœuf, pommes de terre et haricots verts", en: "Beef, potato and green bean skillet" },
    slots: ['lunch', 'dinner'], minutes: 25, veg: false,
    kcal: 490, protein: 34, carbs: 53, fat: 16,
    ingredients: [
      { name: { fr: "Steak haché 5 %", en: "Lean ground beef (5%)" }, qty: 125, unit: 'g', aisle: 'protein' },
      { name: { fr: "Pommes de terre", en: "Potatoes" }, qty: 250, unit: 'g', aisle: 'produce' },
      { name: { fr: "Haricots verts surgelés", en: "Frozen green beans" }, qty: 150, unit: 'g', aisle: 'frozen' },
      { name: { fr: "Oignon", en: "Onion" }, qty: 0.5, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Coupe les pommes de terre en petits dés et fais-les dorer 12 minutes dans l'huile, à couvert.",
        "Ajoute l'oignon et le bœuf émietté, laisse cuire 5 minutes.",
        "Incorpore les haricots verts cuits 6 minutes à l'eau bouillante, sale et poivre."],
      en: ["Dice the potatoes small and brown them for 12 minutes in the oil, covered.",
        "Add the onion and crumbled beef and cook for 5 minutes.",
        "Stir in the green beans, boiled for 6 minutes, and season."] } },

  { id: 'curry_poulet_coco', name: { fr: "Curry de poulet au lait de coco", en: "Coconut chicken curry" },
    slots: ['lunch', 'dinner'], minutes: 25, veg: false,
    kcal: 590, protein: 40, carbs: 69, fat: 17,
    ingredients: [
      { name: { fr: "Blanc de poulet", en: "Chicken breast" }, qty: 130, unit: 'g', aisle: 'protein' },
      { name: { fr: "Lait de coco", en: "Coconut milk" }, qty: 80, unit: 'ml', aisle: 'grocery' },
      { name: { fr: "Poivron", en: "Bell pepper" }, qty: 1, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Riz basmati", en: "Basmati rice" }, qty: 70, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Oignon", en: "Onion" }, qty: 0.5, unit: 'pc', aisle: 'produce' }
    ],
    steps: {
      fr: ["Lance la cuisson du riz.",
        "Fais revenir l'oignon et le poivron en lanières dans une poêle antiadhésive, puis ajoute le poulet en dés.",
        "Quand le poulet est doré, ajoute du curry, le lait de coco et un peu d'eau, puis laisse mijoter 8 minutes.",
        "Sers sur le riz."],
      en: ["Start cooking the rice.",
        "Soften the onion and pepper strips in a non-stick pan, then add the diced chicken.",
        "Once the chicken is browned, add curry powder, the coconut milk and a little water, then simmer for 8 minutes.",
        "Serve over the rice."] } },

  { id: 'pates_pois_chiches_epinards', name: { fr: "Pâtes complètes, pois chiches et épinards", en: "Whole-wheat pasta with chickpeas and spinach" },
    slots: ['lunch', 'dinner'], minutes: 15, veg: true,
    kcal: 610, protein: 30, carbs: 78, fat: 20,
    ingredients: [
      { name: { fr: "Pâtes complètes", en: "Whole-wheat pasta" }, qty: 80, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Pois chiches en conserve", en: "Canned chickpeas" }, qty: 120, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Épinards frais", en: "Fresh spinach" }, qty: 100, unit: 'g', aisle: 'produce' },
      { name: { fr: "Tomates cerises", en: "Cherry tomatoes" }, qty: 100, unit: 'g', aisle: 'produce' },
      { name: { fr: "Parmesan", en: "Parmesan" }, qty: 20, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Cuis les pâtes selon le paquet et garde une louche d'eau de cuisson.",
        "Fais revenir les pois chiches rincés et les tomates cerises 4 minutes dans l'huile.",
        "Ajoute les épinards, les pâtes et un peu d'eau de cuisson, mélange jusqu'à ce que les épinards tombent.",
        "Parsème de parmesan."],
      en: ["Cook the pasta as directed and keep a ladle of the cooking water.",
        "Sauté the rinsed chickpeas and cherry tomatoes for 4 minutes in the oil.",
        "Add the spinach, pasta and a little cooking water and toss until the spinach wilts.",
        "Sprinkle with the Parmesan."] } },

  { id: 'nouilles_crevettes', name: { fr: "Nouilles sautées aux crevettes", en: "Shrimp stir-fried noodles" },
    slots: ['lunch', 'dinner'], minutes: 15, veg: false,
    kcal: 535, protein: 45, carbs: 62, fat: 12,
    ingredients: [
      { name: { fr: "Crevettes cuites décortiquées", en: "Cooked peeled shrimp" }, qty: 150, unit: 'g', aisle: 'protein' },
      { name: { fr: "Nouilles de blé", en: "Wheat noodles" }, qty: 70, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Légumes pour wok surgelés", en: "Frozen stir-fry vegetables" }, qty: 200, unit: 'g', aisle: 'frozen' },
      { name: { fr: "Sauce soja", en: "Soy sauce" }, qty: 2, unit: 'cs', aisle: 'grocery' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Cuis les nouilles selon le paquet et égoutte-les.",
        "Fais sauter les légumes encore surgelés 5 minutes dans l'huile bien chaude.",
        "Ajoute les crevettes, les nouilles et la sauce soja, puis mélange 2 minutes à feu vif."],
      en: ["Cook the noodles as directed and drain.",
        "Stir-fry the vegetables straight from frozen for 5 minutes in hot oil.",
        "Add the shrimp, noodles and soy sauce, then toss for 2 minutes over high heat."] } },

  { id: 'bol_tofu_patate_douce', name: { fr: "Bol de tofu grillé, patate douce et brocoli", en: "Grilled tofu bowl with sweet potato and broccoli" },
    slots: ['lunch', 'dinner'], minutes: 30, veg: true,
    kcal: 570, protein: 35, carbs: 51, fat: 25,
    ingredients: [
      { name: { fr: "Tofu ferme", en: "Firm tofu" }, qty: 150, unit: 'g', aisle: 'protein' },
      { name: { fr: "Patate douce", en: "Sweet potato" }, qty: 200, unit: 'g', aisle: 'produce' },
      { name: { fr: "Brocoli", en: "Broccoli" }, qty: 150, unit: 'g', aisle: 'produce' },
      { name: { fr: "Beurre de cacahuète", en: "Peanut butter" }, qty: 1, unit: 'cs', aisle: 'grocery' },
      { name: { fr: "Sauce soja", en: "Soy sauce" }, qty: 1, unit: 'cs', aisle: 'grocery' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 1, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Enfourne la patate douce en cubes 25 minutes à 200 °C, et ajoute le brocoli pour les 10 dernières minutes.",
        "Fais dorer le tofu en cubes dans l'huile, 6 minutes.",
        "Délaye le beurre de cacahuète avec la sauce soja et un peu d'eau chaude.",
        "Assemble dans un bol et nappe de sauce."],
      en: ["Roast the diced sweet potato for 25 minutes at 200 °C, adding the broccoli for the last 10 minutes.",
        "Brown the cubed tofu in the oil for 6 minutes.",
        "Thin the peanut butter with the soy sauce and a little hot water.",
        "Assemble in a bowl and drizzle with the sauce."] } },

  { id: 'salade_thon_haricots', name: { fr: "Salade de thon, haricots rouges et maïs", en: "Tuna, kidney bean and sweetcorn salad" },
    slots: ['lunch', 'dinner'], minutes: 8, veg: false,
    kcal: 410, protein: 44, carbs: 32, fat: 12,
    ingredients: [
      { name: { fr: "Thon au naturel", en: "Canned tuna in water" }, qty: 120, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Haricots rouges en conserve", en: "Canned kidney beans" }, qty: 120, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Maïs en conserve", en: "Canned sweetcorn" }, qty: 60, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Tomates cerises", en: "Cherry tomatoes" }, qty: 100, unit: 'g', aisle: 'produce' },
      { name: { fr: "Salade verte", en: "Lettuce" }, qty: 60, unit: 'g', aisle: 'produce' },
      { name: { fr: "Huile d'olive", en: "Olive oil" }, qty: 2, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Rince et égoutte les haricots rouges et le maïs.",
        "Mélange-les avec le thon émietté, les tomates cerises coupées et la salade.",
        "Assaisonne avec l'huile, un trait de vinaigre, du sel et du poivre."],
      en: ["Rinse and drain the kidney beans and sweetcorn.",
        "Toss them with the flaked tuna, halved cherry tomatoes and lettuce.",
        "Dress with the oil, a splash of vinegar, salt and pepper."] } },

  { id: 'pizza_tortilla', name: { fr: "Pizza express sur tortilla", en: "Quick tortilla pizza" },
    slots: ['dinner'], minutes: 12, veg: false,
    kcal: 495, protein: 37, carbs: 37, fat: 22,
    ingredients: [
      { name: { fr: "Tortillas de blé", en: "Wheat tortillas" }, qty: 1, unit: 'pc', aisle: 'grocery' },
      { name: { fr: "Mozzarella", en: "Mozzarella" }, qty: 80, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Tomates concassées", en: "Canned chopped tomatoes" }, qty: 100, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Jambon blanc (tranches)", en: "Cooked ham (slices)" }, qty: 2, unit: 'pc', aisle: 'protein' },
      { name: { fr: "Salade verte", en: "Lettuce" }, qty: 60, unit: 'g', aisle: 'produce' }
    ],
    steps: {
      fr: ["Préchauffe le four à 220 °C.",
        "Étale les tomates concassées sur la tortilla, ajoute le jambon en lanières et la mozzarella en tranches.",
        "Enfourne 7 à 8 minutes, jusqu'à ce que les bords soient croustillants.",
        "Sers avec la salade."],
      en: ["Preheat the oven to 220 °C.",
        "Spread the chopped tomatoes over the tortilla, add the ham in strips and the sliced mozzarella.",
        "Bake for 7 to 8 minutes, until the edges are crisp.",
        "Serve with the lettuce."] } },

  { id: 'skyr_miel_amandes', name: { fr: "Skyr, miel et amandes", en: "Skyr with honey and almonds" },
    slots: ['snack'], minutes: 3, veg: true,
    kcal: 260, protein: 24, carbs: 16, fat: 11,
    ingredients: [
      { name: { fr: "Skyr nature", en: "Plain skyr" }, qty: 200, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Amandes", en: "Almonds" }, qty: 20, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Miel", en: "Honey" }, qty: 1, unit: 'cc', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Verse le skyr dans un bol.",
        "Ajoute les amandes concassées et le miel."],
      en: ["Spoon the skyr into a bowl.",
        "Add the chopped almonds and the honey."] } },

  { id: 'pomme_fromage_blanc_cacahuete', name: { fr: "Pomme, fromage blanc et beurre de cacahuète", en: "Apple with fromage blanc and peanut butter" },
    slots: ['snack'], minutes: 5, veg: true,
    kcal: 315, protein: 18, carbs: 29, fat: 14,
    ingredients: [
      { name: { fr: "Pommes", en: "Apples" }, qty: 1, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Fromage blanc", en: "Fromage blanc" }, qty: 200, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Beurre de cacahuète", en: "Peanut butter" }, qty: 1, unit: 'cs', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Coupe la pomme en quartiers.",
        "Mélange le fromage blanc et le beurre de cacahuète.",
        "Trempe les quartiers de pomme dedans."],
      en: ["Cut the apple into wedges.",
        "Mix the fromage blanc with the peanut butter.",
        "Dip the apple wedges in it."] } },

  { id: 'galettes_riz_thon', name: { fr: "Galettes de riz au thon", en: "Rice cakes with tuna" },
    slots: ['snack'], minutes: 5, veg: false,
    kcal: 210, protein: 25, carbs: 21, fat: 3,
    ingredients: [
      { name: { fr: "Galettes de riz", en: "Rice cakes" }, qty: 3, unit: 'pc', aisle: 'grocery' },
      { name: { fr: "Thon au naturel", en: "Canned tuna in water" }, qty: 80, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Fromage blanc", en: "Fromage blanc" }, qty: 40, unit: 'g', aisle: 'dairy' }
    ],
    steps: {
      fr: ["Mélange le thon égoutté avec le fromage blanc, du sel et du poivre.",
        "Répartis sur les galettes de riz et mange aussitôt, avant qu'elles ramollissent."],
      en: ["Mix the drained tuna with the fromage blanc, salt and pepper.",
        "Spread over the rice cakes and eat right away, before they soften."] } },

  { id: 'oeufs_durs_pain', name: { fr: "Œufs durs, pain complet et tomates cerises", en: "Boiled eggs with whole-grain bread and cherry tomatoes" },
    slots: ['snack'], minutes: 12, veg: true,
    kcal: 265, protein: 18, carbs: 21, fat: 12,
    ingredients: [
      { name: { fr: "Œufs", en: "Eggs" }, qty: 2, unit: 'pc', aisle: 'protein' },
      { name: { fr: "Pain complet", en: "Whole-grain bread" }, qty: 40, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Tomates cerises", en: "Cherry tomatoes" }, qty: 100, unit: 'g', aisle: 'produce' }
    ],
    steps: {
      fr: ["Cuis les œufs 9 minutes à l'eau bouillante et passe-les sous l'eau froide.",
        "Écale-les, sale légèrement et mange avec le pain et les tomates cerises."],
      en: ["Boil the eggs for 9 minutes and cool them under cold water.",
        "Peel them, salt lightly and eat with the bread and cherry tomatoes."] } },

  { id: 'houmous_carottes_oeufs', name: { fr: "Houmous, bâtonnets de carotte et œufs durs", en: "Hummus with carrot sticks and boiled eggs" },
    slots: ['snack'], minutes: 12, veg: true,
    kcal: 320, protein: 17, carbs: 16, fat: 21,
    ingredients: [
      { name: { fr: "Houmous", en: "Hummus" }, qty: 40, unit: 'g', aisle: 'grocery' },
      { name: { fr: "Carottes", en: "Carrots" }, qty: 150, unit: 'g', aisle: 'produce' },
      { name: { fr: "Œufs", en: "Eggs" }, qty: 2, unit: 'pc', aisle: 'protein' }
    ],
    steps: {
      fr: ["Cuis les œufs 9 minutes à l'eau bouillante, puis écale-les.",
        "Épluche les carottes et coupe-les en bâtonnets.",
        "Trempe les bâtonnets dans le houmous et mange avec les œufs."],
      en: ["Boil the eggs for 9 minutes, then peel them.",
        "Peel the carrots and cut them into sticks.",
        "Dip the sticks in the hummus and eat with the eggs."] } },

  { id: 'roules_jambon_fromage_blanc', name: { fr: "Roulés de jambon au fromage blanc", en: "Ham and fromage blanc roll-ups" },
    slots: ['snack'], minutes: 5, veg: false,
    kcal: 180, protein: 24, carbs: 8, fat: 6,
    ingredients: [
      { name: { fr: "Jambon blanc (tranches)", en: "Cooked ham (slices)" }, qty: 2, unit: 'pc', aisle: 'protein' },
      { name: { fr: "Fromage blanc", en: "Fromage blanc" }, qty: 100, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Concombre", en: "Cucumber" }, qty: 0.5, unit: 'pc', aisle: 'produce' }
    ],
    steps: {
      fr: ["Assaisonne le fromage blanc avec du sel, du poivre et des herbes si tu en as.",
        "Étale-le sur les tranches de jambon, ajoute des bâtonnets de concombre et roule."],
      en: ["Season the fromage blanc with salt, pepper and herbs if you have some.",
        "Spread it over the ham slices, add cucumber sticks and roll up."] } },

  { id: 'skyr_banane_chocolat', name: { fr: "Skyr, banane et chocolat noir", en: "Skyr with banana and dark chocolate" },
    slots: ['snack'], minutes: 3, veg: true,
    kcal: 280, protein: 22, carbs: 37, fat: 5,
    ingredients: [
      { name: { fr: "Skyr nature", en: "Plain skyr" }, qty: 200, unit: 'g', aisle: 'dairy' },
      { name: { fr: "Bananes", en: "Bananas" }, qty: 1, unit: 'pc', aisle: 'produce' },
      { name: { fr: "Chocolat noir", en: "Dark chocolate" }, qty: 10, unit: 'g', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Coupe la banane en rondelles sur le skyr.",
        "Râpe ou hache le chocolat noir par-dessus."],
      en: ["Slice the banana over the skyr.",
        "Grate or chop the dark chocolate on top."] } },

  { id: 'edamame_soja', name: { fr: "Edamame à la sauce soja", en: "Edamame with soy sauce" },
    slots: ['snack'], minutes: 6, veg: true,
    kcal: 185, protein: 18, carbs: 10, fat: 8,
    ingredients: [
      { name: { fr: "Edamame surgelés", en: "Frozen shelled edamame" }, qty: 150, unit: 'g', aisle: 'frozen' },
      { name: { fr: "Sauce soja", en: "Soy sauce" }, qty: 1, unit: 'cs', aisle: 'grocery' }
    ],
    steps: {
      fr: ["Plonge les edamame 4 minutes dans l'eau bouillante, puis égoutte-les.",
        "Arrose de sauce soja et mange tiède."],
      en: ["Boil the edamame for 4 minutes, then drain.",
        "Drizzle with the soy sauce and eat warm."] } }
];
