--------------
-- Products --
--------------

INSERT INTO product ("id", "name", "price", "info") VALUES 
-- T-Shirts & Tops
('af0f9ceb-4a96-4b6b-b641-f3d9f6bdb494', 'Classic Cotton Tee', 24.99,
 '{"category": "t-shirt", "material": "100% organic cotton", "gender": "unisex", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "White", "brand_line": "Essentials", "season": "all-season", "care_instructions": "Machine wash cold", "fit": "regular", "features": ["tagless", "pre-shrunk"], "fabric_weight": "medium", "origin": "Vietnam", "sustainability": ["organic", "fair-trade"], "style_code": "CT001"}'),

('9e1a43f1-a8d5-41f4-9368-10fd9d3da845', 'Vintage Logo Tee', 29.99,
 '{"category": "t-shirt", "material": "60% cotton, 40% polyester", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "graphic print", "color": "Heather Gray", "brand_line": "Heritage", "season": "all-season", "care_instructions": "Machine wash warm", "fit": "relaxed", "features": ["distressed print", "soft-touch"], "fabric_weight": "medium", "origin": "Bangladesh", "sustainability": ["recycled-polyester"], "style_code": "VT002"}'),

('f24c3f84-db11-43d1-b556-7de3b39c1d88', 'Performance Tank Top', 34.99,
 '{"category": "tank-top", "material": "88% polyester, 12% elastane", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Electric Blue", "brand_line": "ActiveWear", "season": "summer", "care_instructions": "Machine wash cold, hang dry", "fit": "athletic", "features": ["moisture-wicking", "4-way stretch", "racerback"], "fabric_weight": "light", "origin": "Taiwan", "sustainability": ["recycled-materials"], "style_code": "PT003"}'),

('b231903c-6612-453c-a103-9d3a1e78f2cb', 'Striped Long Sleeve', 39.99,
 '{"category": "long-sleeve", "material": "100% cotton", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "horizontal stripes", "color": "Navy/White", "brand_line": "Casual", "season": "spring", "care_instructions": "Machine wash cold", "fit": "slim", "features": ["thumb holes", "curved hem"], "fabric_weight": "light", "origin": "India", "sustainability": ["low-impact-dyes"], "style_code": "LS004"}'),

('3fa41cd1-fcd9-40aa-95f4-b10723f92482', 'Pocket Henley', 44.99,
 '{"category": "henley", "material": "95% cotton, 5% spandex", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL", "3XL"], "age_group": "adult", "design": "solid", "color": "Olive Green", "brand_line": "Comfort", "season": "fall", "care_instructions": "Machine wash warm", "fit": "regular", "features": ["chest pocket", "3-button placket"], "fabric_weight": "medium", "origin": "Mexico", "sustainability": ["water-saving-process"], "style_code": "HN005"}'),

-- Shirts & Blouses
('d37dc2f2-81f3-45ec-b88d-87ab3a47d63b', 'Oxford Button-Down', 59.99,
 '{"category": "shirt", "material": "100% cotton oxford", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Light Blue", "brand_line": "Professional", "season": "all-season", "care_instructions": "Machine wash cold, tumble dry low", "fit": "tailored", "features": ["button-down collar", "chest pocket", "back pleat"], "fabric_weight": "medium", "origin": "China", "sustainability": ["sustainable-cotton"], "style_code": "OX006"}'),

('81043159-ea97-4167-ba29-46b8e89ee136', 'Silk Blend Blouse', 89.99,
 '{"category": "blouse", "material": "70% silk, 30% cotton", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Ivory", "brand_line": "Luxe", "season": "spring", "care_instructions": "Dry clean recommended", "fit": "relaxed", "features": ["hidden buttons", "cuffed sleeves"], "fabric_weight": "light", "origin": "Italy", "sustainability": ["natural-fibers"], "style_code": "SB007"}'),

('d6204b90-530b-4489-990f-de393efbabd3', 'Flannel Plaid Shirt', 54.99,
 '{"category": "shirt", "material": "100% cotton flannel", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL", "3XL"], "age_group": "adult", "design": "plaid", "color": "Red/Black", "brand_line": "Outdoor", "season": "fall", "care_instructions": "Machine wash warm", "fit": "regular", "features": ["dual chest pockets", "button cuffs"], "fabric_weight": "heavy", "origin": "Portugal", "sustainability": ["certified-cotton"], "style_code": "FL008"}'),

('1c4a7239-2f0a-4746-ad8d-33dde73ff284', 'Linen Summer Shirt', 64.99,
 '{"category": "shirt", "material": "100% linen", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Coral", "brand_line": "Resort", "season": "summer", "care_instructions": "Machine wash gentle, hang dry", "fit": "oversized", "features": ["roll-up sleeves", "side slits"], "fabric_weight": "light", "origin": "Lithuania", "sustainability": ["biodegradable"], "style_code": "LN009"}'),

('aac71866-827a-497a-9ca1-6ae834ab3fe6', 'Denim Work Shirt', 69.99,
 '{"category": "shirt", "material": "100% cotton denim", "gender": "unisex", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Medium Wash", "brand_line": "Workwear", "season": "all-season", "care_instructions": "Machine wash cold", "fit": "relaxed", "features": ["snap buttons", "double pockets"], "fabric_weight": "heavy", "origin": "USA", "sustainability": ["recycled-cotton"], "style_code": "DN010"}'),

-- Pants & Jeans
('b8890b68-f9e5-4a8c-be95-b02dba9a77fc', 'Slim Fit Jeans', 79.99,
 '{"category": "jeans", "material": "98% cotton, 2% elastane", "gender": "male", "sizes": ["28", "30", "32", "34", "36", "38"], "age_group": "adult", "design": "solid", "color": "Dark Indigo", "brand_line": "Denim", "season": "all-season", "care_instructions": "Machine wash cold, inside out", "fit": "slim", "features": ["5-pocket design", "YKK zipper"], "fabric_weight": "medium", "origin": "Turkey", "sustainability": ["low-water-wash"], "style_code": "SJ011"}'),

('3f0dbc27-1edb-4b51-b20f-a8bd49adcfd9', 'Yoga Leggings', 68.99,
 '{"category": "leggings", "material": "87% nylon, 13% spandex", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Black", "brand_line": "ActiveWear", "season": "all-season", "care_instructions": "Machine wash cold, hang dry", "fit": "compression", "features": ["high-waist", "side pocket", "4-way stretch"], "fabric_weight": "medium", "origin": "Vietnam", "sustainability": ["recycled-nylon"], "style_code": "YL012"}'),

('61f10210-d0c8-4c79-9eae-3e7bdfe5fdb1', 'Chino Pants', 64.99,
 '{"category": "pants", "material": "97% cotton, 3% spandex", "gender": "male", "sizes": ["30", "32", "34", "36", "38", "40"], "age_group": "adult", "design": "solid", "color": "Khaki", "brand_line": "Casual", "season": "spring", "care_instructions": "Machine wash warm", "fit": "straight", "features": ["flat front", "welt pockets"], "fabric_weight": "medium", "origin": "Bangladesh", "sustainability": ["organic-cotton"], "style_code": "CH013"}'),

('2d6032dd-036f-4816-94cf-010e323e03d8', 'Wide Leg Trousers', 89.99,
 '{"category": "trousers", "material": "65% polyester, 35% viscose", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Charcoal", "brand_line": "Professional", "season": "all-season", "care_instructions": "Machine wash cold, hang dry", "fit": "wide-leg", "features": ["high-rise", "invisible zipper"], "fabric_weight": "medium", "origin": "China", "sustainability": ["eco-viscose"], "style_code": "WL014"}'),

('2a7f8f56-7254-4987-b350-8d35df2a8112', 'Cargo Shorts', 49.99,
 '{"category": "shorts", "material": "100% cotton ripstop", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Army Green", "brand_line": "Outdoor", "season": "summer", "care_instructions": "Machine wash warm", "fit": "relaxed", "features": ["6 pockets", "drawstring waist"], "fabric_weight": "medium", "origin": "Cambodia", "sustainability": ["durable-design"], "style_code": "CS015"}'),

-- Dresses & Skirts
('bb026131-94f5-4e22-a137-c7dae3e02877', 'Summer Sundress', 74.99,
 '{"category": "dress", "material": "100% cotton voile", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "floral print", "color": "Yellow Floral", "brand_line": "Resort", "season": "summer", "care_instructions": "Machine wash gentle", "fit": "a-line", "features": ["adjustable straps", "side pockets"], "fabric_weight": "light", "origin": "India", "sustainability": ["natural-dyes"], "style_code": "SD016"}'),

('17dd60f1-2cd6-4d7c-b43b-6fa0a41a7cb7', 'Midi Wrap Dress', 94.99,
 '{"category": "dress", "material": "95% modal, 5% spandex", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Burgundy", "brand_line": "Elegant", "season": "fall", "care_instructions": "Machine wash cold", "fit": "wrap", "features": ["self-tie belt", "v-neck"], "fabric_weight": "medium", "origin": "Romania", "sustainability": ["sustainable-modal"], "style_code": "WD017"}'),

('7998173b-d25d-4925-b7eb-83fab0ecc0a5', 'Denim Mini Skirt', 54.99,
 '{"category": "skirt", "material": "99% cotton, 1% elastane", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Light Wash", "brand_line": "Denim", "season": "summer", "care_instructions": "Machine wash cold", "fit": "mini", "features": ["raw hem", "5-pocket style"], "fabric_weight": "medium", "origin": "Mexico", "sustainability": ["recycled-cotton"], "style_code": "MS018"}'),

('636dfe84-07a6-4b40-a435-e7ffdc834118', 'Pleated Maxi Skirt', 79.99,
 '{"category": "skirt", "material": "100% polyester chiffon", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Emerald Green", "brand_line": "Evening", "season": "spring", "care_instructions": "Hand wash cold", "fit": "maxi", "features": ["elastic waist", "full lining"], "fabric_weight": "light", "origin": "China", "sustainability": ["recycled-polyester"], "style_code": "PS019"}'),

('65851378-1710-4db6-a383-31636b69a8db', 'Shirt Dress', 84.99,
 '{"category": "dress", "material": "55% linen, 45% cotton", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "striped", "color": "Blue/White Stripe", "brand_line": "Casual", "season": "summer", "care_instructions": "Machine wash cold", "fit": "straight", "features": ["button-front", "belt included"], "fabric_weight": "medium", "origin": "Portugal", "sustainability": ["natural-blend"], "style_code": "SD020"}'),

-- Outerwear
('4a6ddaff-5fa8-4637-8ac8-b1dce4cd4b40', 'Bomber Jacket', 129.99,
 '{"category": "jacket", "material": "100% nylon shell, polyester fill", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Black", "brand_line": "Urban", "season": "fall", "care_instructions": "Machine wash cold", "fit": "regular", "features": ["ribbed cuffs", "dual pockets", "YKK zipper"], "fabric_weight": "medium", "origin": "Vietnam", "sustainability": ["recycled-fill"], "style_code": "BJ021"}'),

('b462c1c5-269a-41c4-bdb7-2b75017c22aa', 'Trench Coat', 199.99,
 '{"category": "coat", "material": "100% cotton gabardine", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Beige", "brand_line": "Classic", "season": "spring", "care_instructions": "Dry clean only", "fit": "tailored", "features": ["double-breasted", "belt", "storm flap"], "fabric_weight": "heavy", "origin": "UK", "sustainability": ["timeless-design"], "style_code": "TC022"}'),

('a62f160e-e63c-474e-9d09-1a88914f92cb', 'Puffer Vest', 89.99,
 '{"category": "vest", "material": "100% polyester, down alternative fill", "gender": "unisex", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Navy", "brand_line": "Outdoor", "season": "fall", "care_instructions": "Machine wash cold", "fit": "regular", "features": ["zip pockets", "packable"], "fabric_weight": "light", "origin": "China", "sustainability": ["animal-free"], "style_code": "PV023"}'),

('c24e8d11-d590-4e8f-a181-ba18fd3a4085', 'Rain Jacket', 149.99,
 '{"category": "jacket", "material": "100% polyester with DWR coating", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Forest Green", "brand_line": "Outdoor", "season": "spring", "care_instructions": "Machine wash cold", "fit": "regular", "features": ["waterproof", "packable hood", "sealed seams"], "fabric_weight": "light", "origin": "Taiwan", "sustainability": ["PFC-free"], "style_code": "RJ024"}'),

('90acc3cb-f745-41a3-a1a6-1032189fd921', 'Wool Peacoat', 249.99,
 '{"category": "coat", "material": "80% wool, 20% nylon", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Camel", "brand_line": "Luxe", "season": "winter", "care_instructions": "Dry clean only", "fit": "fitted", "features": ["double-breasted", "welt pockets"], "fabric_weight": "heavy", "origin": "Italy", "sustainability": ["natural-wool"], "style_code": "PC025"}'),

-- Activewear
('f14dc0c1-95a5-4293-97e7-304d9e889077', 'Running Shorts', 44.99,
 '{"category": "shorts", "material": "90% polyester, 10% spandex", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Royal Blue", "brand_line": "ActiveWear", "season": "summer", "care_instructions": "Machine wash cold", "fit": "athletic", "features": ["liner", "zip pocket", "reflective details"], "fabric_weight": "light", "origin": "Vietnam", "sustainability": ["recycled-polyester"], "style_code": "RS026"}'),

('505fabe2-9931-4e87-aa21-da6a175980ab', 'Sports Bra', 54.99,
 '{"category": "sports-bra", "material": "85% nylon, 15% elastane", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Hot Pink", "brand_line": "ActiveWear", "season": "all-season", "care_instructions": "Machine wash cold, hang dry", "fit": "compression", "features": ["racerback", "removable pads", "moisture-wicking"], "fabric_weight": "medium", "origin": "Taiwan", "sustainability": ["bluesign-approved"], "style_code": "SB027"}'),

('3293ee28-abc1-4e91-bdbf-9782c0417d9c', 'Track Pants', 69.99,
 '{"category": "pants", "material": "95% polyester, 5% elastane", "gender": "unisex", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "side stripe", "color": "Black/White", "brand_line": "ActiveWear", "season": "all-season", "care_instructions": "Machine wash warm", "fit": "tapered", "features": ["elastic waist", "zip ankles", "side pockets"], "fabric_weight": "medium", "origin": "Bangladesh", "sustainability": ["recycled-materials"], "style_code": "TP028"}'),

('32909ecc-7084-4f5b-8831-8f57e7e13b10', 'Compression Tights', 79.99,
 '{"category": "tights", "material": "82% polyester, 18% spandex", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Charcoal", "brand_line": "Performance", "season": "all-season", "care_instructions": "Machine wash cold", "fit": "compression", "features": ["flatlock seams", "ankle zips", "phone pocket"], "fabric_weight": "medium", "origin": "Taiwan", "sustainability": ["recycled-fabric"], "style_code": "CT029"}'),

('6626c879-5b66-4f87-8841-f326c2a4c1fc', 'Hoodie Sweatshirt', 64.99,
 '{"category": "hoodie", "material": "80% cotton, 20% polyester fleece", "gender": "unisex", "sizes": ["XS", "S", "M", "L", "XL", "XXL", "3XL"], "age_group": "adult", "design": "solid", "color": "Heather Gray", "brand_line": "Comfort", "season": "fall", "care_instructions": "Machine wash warm", "fit": "relaxed", "features": ["kangaroo pocket", "drawstring hood"], "fabric_weight": "heavy", "origin": "Mexico", "sustainability": ["organic-cotton-blend"], "style_code": "HS030"}'),

-- Kids Clothing
('c801372a-9210-45fb-888a-505b11489399', 'Kids Graphic Tee', 19.99,
 '{"category": "t-shirt", "material": "100% cotton", "gender": "unisex", "sizes": ["2T", "3T", "4T", "5", "6", "7", "8"], "age_group": "child", "design": "dinosaur print", "color": "Green", "brand_line": "Kids", "season": "all-season", "care_instructions": "Machine wash warm", "fit": "regular", "features": ["tagless", "reinforced seams"], "fabric_weight": "medium", "origin": "India", "sustainability": ["certified-safe-dyes"], "style_code": "KT031"}'),

('07bc95c7-995c-48fc-9e1f-36a37070998e', 'Girls Tutu Dress', 34.99,
 '{"category": "dress", "material": "95% cotton, 5% spandex with tulle", "gender": "female", "sizes": ["2T", "3T", "4T", "5", "6", "7"], "age_group": "child", "design": "solid with tulle skirt", "color": "Pink", "brand_line": "Kids", "season": "spring", "care_instructions": "Hand wash cold", "fit": "a-line", "features": ["elastic waist", "cotton lining"], "fabric_weight": "light", "origin": "China", "sustainability": ["safe-materials"], "style_code": "TD032"}'),

('5bd7a82c-f951-43d7-a61d-938e253eb1bd', 'Boys Cargo Pants', 39.99,
 '{"category": "pants", "material": "100% cotton twill", "gender": "male", "sizes": ["4", "5", "6", "7", "8", "10", "12"], "age_group": "child", "design": "solid", "color": "Navy", "brand_line": "Kids", "season": "all-season", "care_instructions": "Machine wash warm", "fit": "relaxed", "features": ["adjustable waist", "reinforced knees"], "fabric_weight": "medium", "origin": "Bangladesh", "sustainability": ["durable-construction"], "style_code": "CP033"}'),

('4d1fd1f6-f36d-4b7d-b93a-432d22fd8de0', 'Teen Denim Jacket', 59.99,
 '{"category": "jacket", "material": "100% cotton denim", "gender": "unisex", "sizes": ["S", "M", "L", "XL"], "age_group": "teen", "design": "solid", "color": "Medium Wash", "brand_line": "Youth", "season": "spring", "care_instructions": "Machine wash cold", "fit": "regular", "features": ["button front", "chest pockets"], "fabric_weight": "medium", "origin": "Vietnam", "sustainability": ["lasting-quality"], "style_code": "DJ034"}'),

('939aa30e-0478-48d6-9aa3-6e7f656f7f7d', 'Kids Fleece Pajamas', 29.99,
 '{"category": "pajamas", "material": "100% polyester fleece", "gender": "unisex", "sizes": ["4", "5", "6", "7", "8", "10"], "age_group": "child", "design": "star print", "color": "Blue/White", "brand_line": "Kids", "season": "winter", "care_instructions": "Machine wash warm", "fit": "relaxed", "features": ["elastic waist", "flame-resistant"], "fabric_weight": "medium", "origin": "China", "sustainability": ["safety-certified"], "style_code": "PJ035"}'),

-- Accessories & Underwear
('a8cd5de1-1830-4656-9f87-c78968641379', 'Boxer Briefs 3-Pack', 39.99,
 '{"category": "underwear", "material": "95% cotton, 5% elastane", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid pack", "color": "Black/Gray/Navy", "brand_line": "Essentials", "season": "all-season", "care_instructions": "Machine wash warm", "fit": "fitted", "features": ["tagless", "comfort waistband"], "fabric_weight": "light", "origin": "Vietnam", "sustainability": ["organic-cotton"], "style_code": "BB036"}'),

('2a5ebef0-704f-4685-9240-7cd6da77c652', 'Seamless Bralette', 34.99,
 '{"category": "bralette", "material": "92% nylon, 8% elastane", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Nude", "brand_line": "Comfort", "season": "all-season", "care_instructions": "Hand wash cold", "fit": "light support", "features": ["removable pads", "seamless"], "fabric_weight": "light", "origin": "China", "sustainability": ["minimal-waste-design"], "style_code": "BR037"}'),

('232f9430-1bad-4762-b9db-42e0686abcd2', 'Crew Socks 6-Pack', 24.99,
 '{"category": "socks", "material": "80% cotton, 18% polyester, 2% elastane", "gender": "unisex", "sizes": ["S", "M", "L"], "age_group": "adult", "design": "mixed colors", "color": "Assorted", "brand_line": "Basics", "season": "all-season", "care_instructions": "Machine wash warm", "fit": "crew", "features": ["cushioned sole", "arch support"], "fabric_weight": "medium", "origin": "Turkey", "sustainability": ["recycled-polyester"], "style_code": "CS038"}'),

('46379ed4-7f6c-495e-bf25-854f6e5d59b9', 'Leather Belt', 49.99,
 '{"category": "belt", "material": "100% genuine leather", "gender": "male", "sizes": ["30", "32", "34", "36", "38", "40", "42"], "age_group": "adult", "design": "solid", "color": "Brown", "brand_line": "Accessories", "season": "all-season", "care_instructions": "Wipe clean", "fit": "adjustable", "features": ["metal buckle", "1.5 inch width"], "fabric_weight": "heavy", "origin": "India", "sustainability": ["vegetable-tanned"], "style_code": "LB039"}'),

('a4bdcdb2-e88e-449f-92dd-14beed44a1a0', 'Baseball Cap', 29.99,
 '{"category": "hat", "material": "100% cotton twill", "gender": "unisex", "sizes": ["One Size"], "age_group": "adult", "design": "embroidered logo", "color": "Black", "brand_line": "Accessories", "season": "summer", "care_instructions": "Spot clean", "fit": "adjustable", "features": ["curved brim", "metal closure"], "fabric_weight": "medium", "origin": "China", "sustainability": ["organic-cotton"], "style_code": "BC040"}'),

-- Sleepwear & Loungewear
('fb4dd44e-3bbe-4d57-ac4c-50e7545c4f3d', 'Pajama Set', 54.99,
 '{"category": "pajamas", "material": "100% cotton jersey", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "polka dots", "color": "Pink/White", "brand_line": "Sleep", "season": "all-season", "care_instructions": "Machine wash warm", "fit": "relaxed", "features": ["button-up top", "elastic waist bottom"], "fabric_weight": "light", "origin": "Bangladesh", "sustainability": ["soft-cotton"], "style_code": "PS041"}'),

('80b93529-71de-45dc-85fd-1e79c8c36d1e', 'Lounge Shorts', 34.99,
 '{"category": "shorts", "material": "60% cotton, 40% modal", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Gray", "brand_line": "Lounge", "season": "summer", "care_instructions": "Machine wash cold", "fit": "loose", "features": ["drawstring", "side pockets"], "fabric_weight": "light", "origin": "Vietnam", "sustainability": ["modal-blend"], "style_code": "LS042"}'),

('19da43ba-daab-4fec-a2c7-0545683e6e56', 'Silk Nightgown', 89.99,
 '{"category": "nightgown", "material": "100% mulberry silk", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Champagne", "brand_line": "Luxe", "season": "all-season", "care_instructions": "Hand wash cold", "fit": "slip", "features": ["adjustable straps", "lace trim"], "fabric_weight": "light", "origin": "China", "sustainability": ["natural-silk"], "style_code": "SN043"}'),

('4c0b77a4-5f57-4837-9408-02a01329f4d5', 'Terry Cloth Robe', 79.99,
 '{"category": "robe", "material": "100% cotton terry", "gender": "unisex", "sizes": ["S/M", "L/XL", "XXL"], "age_group": "adult", "design": "solid", "color": "White", "brand_line": "Spa", "season": "all-season", "care_instructions": "Machine wash warm", "fit": "regular", "features": ["shawl collar", "belt", "pockets"], "fabric_weight": "heavy", "origin": "Turkey", "sustainability": ["absorbent-cotton"], "style_code": "TR044"}'),

('f378c6d5-0c49-4172-b8ee-41e4aa70c771', 'Thermal Underwear Set', 49.99,
 '{"category": "thermal", "material": "95% polyester, 5% spandex", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Heather Gray", "brand_line": "Winter", "season": "winter", "care_instructions": "Machine wash warm", "fit": "fitted", "features": ["moisture-wicking", "4-way stretch"], "fabric_weight": "medium", "origin": "China", "sustainability": ["thermal-efficiency"], "style_code": "TU045"}'),

-- Swimwear
('d71a1c2c-0750-4b23-a62b-f9df29c67385', 'Board Shorts', 59.99,
 '{"category": "swimwear", "material": "92% polyester, 8% elastane", "gender": "male", "sizes": ["S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "tropical print", "color": "Blue/Green", "brand_line": "Beach", "season": "summer", "care_instructions": "Rinse after use, machine wash cold", "fit": "regular", "features": ["quick-dry", "cargo pocket", "drawstring"], "fabric_weight": "light", "origin": "Thailand", "sustainability": ["recycled-polyester"], "style_code": "BS046"}'),

('bf4bad04-a57a-433f-b4bc-25310eed8e97', 'One-Piece Swimsuit', 79.99,
 '{"category": "swimwear", "material": "82% nylon, 18% elastane", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "color block", "color": "Black/White", "brand_line": "Swim", "season": "summer", "care_instructions": "Hand wash cold", "fit": "athletic", "features": ["UV protection", "chlorine resistant", "removable cups"], "fabric_weight": "medium", "origin": "Brazil", "sustainability": ["long-lasting"], "style_code": "OS047"}'),

('31fa09a0-b16d-4083-b2fb-480f48e84566', 'Bikini Set', 69.99,
 '{"category": "swimwear", "material": "85% polyester, 15% elastane", "gender": "female", "sizes": ["XS", "S", "M", "L", "XL"], "age_group": "adult", "design": "solid", "color": "Coral", "brand_line": "Beach", "season": "summer", "care_instructions": "Hand wash cold", "fit": "moderate coverage", "features": ["adjustable straps", "removable padding"], "fabric_weight": "light", "origin": "Vietnam", "sustainability": ["eco-fabric"], "style_code": "BK048"}'),

('077e8d9a-229e-4846-b5c7-9715e9131086', 'Swim Trunks', 44.99,
 '{"category": "swimwear", "material": "100% polyester", "gender": "male", "sizes": ["4", "5", "6", "7", "8", "10", "12"], "age_group": "child", "design": "shark print", "color": "Navy/Blue", "brand_line": "Kids", "season": "summer", "care_instructions": "Machine wash cold", "fit": "regular", "features": ["elastic waist", "mesh lining", "UPF 50+"], "fabric_weight": "light", "origin": "China", "sustainability": ["sun-protection"], "style_code": "ST049"}'),

('6326143a-9640-4ea7-b5f1-43988b482c53', 'Rash Guard', 49.99,
 '{"category": "swimwear", "material": "88% polyester, 12% elastane", "gender": "unisex", "sizes": ["XS", "S", "M", "L", "XL", "XXL"], "age_group": "adult", "design": "solid", "color": "Navy", "brand_line": "Surf", "season": "summer", "care_instructions": "Rinse after use, hang dry", "fit": "athletic", "features": ["UPF 50+", "flatlock seams", "long sleeve"], "fabric_weight": "light", "origin": "Taiwan", "sustainability": ["sun-safe"], "style_code": "RG050"}');

---------------
-- Customers --
---------------

INSERT INTO customer (id, email, gender, date_of_birth, location) VALUES
(
  'ea16ab34-44b5-44fc-94a0-50ee51f185e2',
  'rob@cockroachlabs.com',
  'male',
  '1987-01-01',
  st_point(51.538861, -0.141642)
);

---------------
-- Purchases --
---------------

INSERT INTO purchase (id, customer_id, total, status) VALUES
  -- My "summer" shop.
  ('59979e6c-b360-4f8e-8807-7897cf2b50d2', 'ea16ab34-44b5-44fc-94a0-50ee51f185e2', 150.97, 'dispatched'),

  -- My "winter" shop.
  ('f6984441-974e-4acf-b075-90df06d5afd8', 'ea16ab34-44b5-44fc-94a0-50ee51f185e2', 50.00, 'dispatched'),

  -- My "holiday" shop.
  ('18471cf6-4de9-4aaa-84bc-397c7a7f0d8c', 'ea16ab34-44b5-44fc-94a0-50ee51f185e2', 299.98, 'dispatched');

INSERT INTO purchase_item (purchase_id, product_id, quantity) VALUES
  -- My "summer" shop.
  ('59979e6c-b360-4f8e-8807-7897cf2b50d2', 'af0f9ceb-4a96-4b6b-b641-f3d9f6bdb494', 4),
  ('59979e6c-b360-4f8e-8807-7897cf2b50d2', '2a7f8f56-7254-4987-b350-8d35df2a8112', 2),

  -- My "winter" shop.
  ('59979e6c-b360-4f8e-8807-7897cf2b50d2', '4a6ddaff-5fa8-4637-8ac8-b1dce4cd4b40', 1),
  ('59979e6c-b360-4f8e-8807-7897cf2b50d2', 'c24e8d11-d590-4e8f-a181-ba18fd3a4085', 1),

  -- My "holiday" shop.
  ('59979e6c-b360-4f8e-8807-7897cf2b50d2', '80b93529-71de-45dc-85fd-1e79c8c36d1e', 1),
  ('59979e6c-b360-4f8e-8807-7897cf2b50d2', 'd71a1c2c-0750-4b23-a62b-f9df29c67385', 1);