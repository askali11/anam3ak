// Quartiers par ville et par secteur (arrondissement, annexe administrative ou commune voisine).
// Sources principales : référentiels des prix immobiliers de la DGI (Casablanca 2016, autres villes 2015),
// complétés avec des adresses d'annuaire.
// Pour ajouter un quartier, l'écrire dans la ligne de son secteur, séparé par une virgule.
const QUARTIERS = Object.fromEntries(Object.entries({
  'Casablanca': {
    'Aïn Chock': 'Aïn Chock, Al Moustakbal, Bellevue, Californie, Casanearshore, Cité Oued Al Makhazine, Derb Al Khir, Haddaouia, Hay Achchabab, Hay Al Andalous, Hay Chrifa, Hay El Fadl, Hay El Fath, Hay El Ousra, Hay Moulay Abdellah, Hay Najah, Hay Rmila, Hay Yasmina, Inara 1, Inara 2, Inara 3, Lamkansa, Mandarouna, Polo Est, Quartier Badr, Quartier Taibi, Roseraie, Sidi Maârouf, Technopark, Vermont',
    'Aïn Sebaâ': 'Aïn Sebaâ, Beaulieu, Beausite, Carrières Centrales, Cité OCP, Cité Oudaya, Dar Lamane, Dar Salama, Derb Rocher, Douar Moumnia, Douar Ouasti, Espérance, Hay Castor, Hay CIL, Hay Hafida, Hay Nzaha, Hay Saïda, Hay Smara, Hay Timsit, Oukacha, Quartier industriel, Saloma',
    'Al Fida': 'Al Fida, Derb Chorfa Tolba, Derb Fouqara, Derb Korea, Derb Mesfioui, Derb Mimouna, Derb Sultan, Derb Tarablouse, Grigouane, Hay Aïn Chifa, Hay Al Amal, Hay Al Woroud, Hay Bine Lamdoune, Hay Drissia, Hay El Andalous, Hay El Farah, Hay El Masjid, Hay Lalla Yaqout, Hay Omar Ibn El Khattab, Hay Riad El Ali, Hay Sidi Maârouf, Hay Tissir 1, Place Sraghna',
    'Anfa': 'Aïn Diab, Anfa, Anfa Place, Anfa Supérieur, Bourgogne Ouest, Dawliz, El Hank, Hay Lopez, Hay Tassahoul Sud, Quartier Ambar, Quartier Doha, Quartier Hamria, Quartier Manzah, Quartier ONE, Quartier Zemmouria, Racine, Sindibad, Val d\'Anfa',
    'Ben M\'Sick': 'Artisanat, Belhassan El Ouazzani (Kalogera), Ben M\'Sick, Cité Djemaâ, Dar Touzani, Derb Douam, Derb Friha, Derb Khlifa, Derb Koudia, Derb Laâdam, Derb Moulay Bouchaib, Derb Salama, Hassania, Hay Hakam, Hay Jawadi, Hay Ksar Labhar, Hay Mansour, Hay Messoudia, Hay Othmania, Ifriquia, Itissal, Jamila 1, Jamila 2',
    'Hay Hassani': 'Beauséjour, Casa Anfa, CIL, Cité de l\'Union, Cité de Police, Cité des Jeunes, Cité Laya, Cité Walili, Derb El Amal, Derb Jamila, El Baraka, El Wifak, Ferme Bretonne, Haj Fateh, Hay Chadia, Hay El Alia, Hay El Azhari, Hay El Hana, Hay El Horia, Hay El Houbous, Hay El Ward, Hay Erraha, Hay Essafaâ, Hay Essalam, Hay Hassani, Hay Raja, Hay Saâda (Mazola), Laymoune, Lissasfa, Longchamps, Nassim, Oulad Abbou, Oulfa, Sidi Abderrahman, Sidi Al Khadir',
    'Hay Mohammadi': 'Bloc Bennani, Bloc CIFM, Bloc Riad, Bloc Saâda, Cité ONCF, Cité Zerktouni, Derb Attakadoum, Derb El Amal, Derb Kastor, Derb Koudia, Derb Moulay Cherif, Derb Saâd, Derb Wafa, Hay Al Madrassa, Hay Bechar El Khair, Hay Massira, Hay Mohammadi, Hay Mountigui, Hay Moustakbal, Hay Socica, La Villette',
    'Maârif': 'Bachkou, Batha, Cité Mehdia, Cité Plateau, Derb Ghallef, Famille Française, France Ville, Haj Abdellah, Hay Raja, Hermitage, Hippodrome, Les Hôpitaux, Les Princesses, Maârif, Maârif Extension, Oasis, Palmiers, Polo Ouest, Quartier Berger, Quartier Yasmina, Racine Est et Sud, Riviera, Tantonville, Val Fleuri',
    'Méchouar': 'Méchouar de Casablanca',
    'Mers Sultan': 'Al Alami, Derb Bouchentouf, Derb Espagne, Derb Lbaladiya, El Miter, Habous, Hay Dakhla, Hay Essorour, Hay Smara, La Gironde, Mers Sultan, Quartier 2 Mars, Quartier Boujdour, Quartier Laâyoune',
    'Moulay Rachid': 'Bournazel, El Madina El Jadida, El Manzah, Hay Al Massira 1, Hay Al Massira 2, Hay Al Massira 3, Hay El Falah, Hay Rahma, Hay Raja, Hay Sadri, Jaouhara, Moulay Rachid (groupes 1 à 6), Ouled Ghanem, Ouled Hares, Quartier industriel',
    'Roches Noires': 'Aïn Borja, Belvédère, Cité Oulad Ziane, Hay Adil, Hay Al Massira, Hay Amine, Hay Arsalane, Hay Azzeddine, Hay Chadia, Hay Dakhla, Hay Hakam, Hay Jamal, Hay La Gare, Hay Lamyaâ, Hay Minou, Hay Mourad, Hay Palestine, Hay Souarat, Hay Tissir 2, Quartier Bahmad, Quartier Douane, Quartier Les Camps, Roches Noires',
    'Sbata': 'Derb Douam, Derb Khalid, Derb Lahjar, Hay El Houda, Hay Laâlou, Jamila 3, Jamila 4, Jamila 5, Jamila 6, Jamila 7, Salmia 1, Salmia 2, Sbata, Sidi Ahmed Belhcen',
    'Sidi Belyout': 'Ancienne Médina, Bourgogne Nord, Centre-ville, Derb des Anglais, Derb Omar, Derb Tazi, Foncière, Gauthier, Hay Tassahoul Nord, La Moricière, Lusitania, Marina de Casablanca, Parc de la Ligue Arabe, Place Bandoeng, Quartier Cuba, Sour Jdid, Verdun',
    'Sidi Bernoussi': 'Amal, Bernoussi, Bloc Farid, Bloc Slaoui, Derb Maâguize (CFIM), Douar Boulahiya, Groupe Zénata, Hay Al Wifak, Hay El Qods, Hay Katafa, Hay Moubaraka, Hay Saâda, Hay Takadoum, Hay Tarik, Mansour, Quartier industriel, Riad El Bernoussi',
    'Sidi Moumen': 'Attacharouk, Carrière Thomas, Chimicolor, Dyour Marrakech, Hay Al Azhar, Hay Anassi, Hay Assalam, Hay Douma, Hay Ennahda, Hay Kapissine, Hay Karia, Hay Moulay Smail, Hay Rekbout, Madinati, Panorama, Sidi Moumen Jdid, Sidi Moumen Lakdim, Walili',
    'Sidi Othmane': 'Derb Al Baladia, Derb Mokhtar Soussi, Dyar Salam, Hay Ennour, Hay Lalla Meriem, Hay Mabrouka, Hay Salama, Sidi Othmane'
  },
  'Rabat': {
    'Agdal-Ryad': 'Agdal, Chaumière, Hay El Guich, Hay Ryad, Les Orangers, Madinat Al Irfane, Ryad Al Andalous',
    'Hassan': 'Akkari, Centre-ville, Diour Jamaa, Hassan, Kasbah des Oudayas, Kébibat, Médina, Mellah, Océan',
    'Souissi': 'Cité Militaire, OLM Souissi, Plateau Akreuch, Souissi',
    'Touarga': 'Touarga',
    'Yacoub El Mansour': 'Al Kamra, Al Kouass, Al Massira, Amal 1 à 6, Bouitat, Chbanate, Cité Yacoub El Mansour (CYM), Douar Haj Kacem, Douar Kora, Hay El Fath, Hay El Manzeh, Hay Lahbass, J3, Quartier industriel',
    'Youssoufia': 'Aviation, Bou Regreg, Chellah, Cité Sidi Khalifa, Douar Doum, Hay Errachad, Hay Farah, Hay Inbiat, Hay Nahda 1, Hay Nahda 2, Mabella, Rommani, Takaddoum, Youssoufia Est, Youssoufia Ouest'
  },
  'Fès': {
    'Agdal': 'Agdal, Aït Skatto, Atlas, Champ de Courses, Dokkarate, Hay Farah, Hay Mouaddafine, Hay Najah, Hay Tarik, Lido, Oued El Mehraz, Oued Fès, Ville Nouvelle',
    'Fès Médina': 'Andalous, Bab Khoukha, Bab Zitoun, Batha, Chrablliyine, Douh, Fekharine, Foundouk Lihoudi, Guerniz, Guerwawa, Kettanine, Laayoun, Lablida, Lamtiyine, Makhfiya, Qalqliyine, Ras Jnane, Sidi Boujida, Sidi Laaouad, Talaa Lakbira, Talaa Sghira, Zenchfour, Ziat',
    'Jnane El Ouard': 'Aïn Nokbi, Jnanate, Jnane El Ouard, Sehb El Ouard, Shrij Ghnaoua',
    'Méchouar Fès Jdid': 'Boulkhssissate, Fès Jdid, Hay Moulay Abdellah, Mellah',
    'Mérinides': 'Aïn Kadous, Bab Siffer, Chabbat Labziz, Dhar Lakhmiss, Hay Benslimane, Hay Daiaa, Hay El Mohammadi, Hay Hassani, Hay Laalou, Hay Mabrouka, Hay Mcella, Hay Oued Fès, Hay Tghat, Hay Wifak',
    'Saïss': 'Aouinet El Hajjaj, Daiat Benabdellah, Douar Bel Mhenni, Hay Al Wafae, Hay Hassani, Montfleuri, Narjiss, Route de Sefrou, Route d\'Imouzzer, Saïss, Sidi Brahim, Sidi Hrazem, Zohour',
    'Zouagha': 'Aïn Smen, Al Adarissa, Bensouda, Blad Bredella, Diamant Vert, Fath Ljadid, Hay Al Amir, Hay Badr, Hay Massira, Hay Nakhil, Hay Rachidia, Hay Saada, Karaouyine, Nouzha, Quartier industriel Bensouda, Quartier Zitoune, Riad, Route Aïn Chkef, Zouagha Bas, Zouagha Haut'
  },
  'Meknès': {
    'Agdal': 'Agdal, Bab Nouara, Jnane Ben Hlima, Kasbat Hadrach',
    'Anciens Combattants': 'Anciens Combattants, Hay Ennasser, Ibn Sina, Ismailia 2, Sophal',
    'Ancienne Médina': 'Al Anouar, Bab Berrima, Dar Smen, Derb El Kannout, Dhar Sjen, Hammam Jdid, Jamaa Zitouna, Kaa Ouarda, Mellah Lakdim, Rouamzine, Tizimi, Touta',
    'Bassatine': 'Aïn Slougui, Al Amouria, Alia, El Bassatine, OLM, Saadat Laayoune, Youssoufia',
    'Beni M\'Hamed': 'Al Ahmadia, Al Othmania, Beni M\'Hamed, Diour Jdad, Douar Jaafar, Les Cèdres, Sahara 2, Saramito, Sbata, Touargua, Yassine',
    'Borj Moulay Omar': 'Belair, Borj Moulay Omar, Oum Rabie',
    'Hamria': 'Al Andalous, Al Mountazah, Belle Vue, El Baladia, Hamria (Ville Nouvelle), Ismailia 8, La Patrouilleuse, Place des Armes, Ras Aghil, Zitouna',
    'Kortoba et Al Wahda': 'Hay Al Wahda, Kortoba',
    'Marjane': 'Al Atlas, Jnane Meknès, Laaouija, Marjane 2, Marjane 3, Marjane Amicale',
    'Méchouar Stinia': 'Dar Lekbira, Derb El Anboub, Driba, Lalla Ouda',
    'Mimosa et Manar': 'Bnou Rochd, Errayhane, Manar, Mimosa',
    'Ouislane': 'Ouislane',
    'Plaisance et Hacienda': 'Al Massira, Hacienda, Hay Moulay Ismail, Joie de Vivre, Plaisance',
    'Ryad': 'Al Attaouiya, Al Inbiat, Al Mansour, Diour Essalam, Douar Jbala, El Borj El Machkouk, Hay Attakaddoum, Kasbat Sidi Saïd, Ryad, Salma, Six Novembre',
    'Sidi Amer': 'Bab Abou El Amayer, El Mers, Quartier Berrada, Sidi Amer',
    'Sidi Baba': 'Blad Lakhmiss, Douar Lakdim, Rdaya, Sidi Baba, Walili',
    'Sidi Bouzekri': 'Belle Vue 3, La Touraine, Sidi Bouzekri',
    'Sidi Saïd et Zerhounia': 'Dakhla, El Wifaq, Hay Salam, Oujeh Arousse, Sidi Saïd, Tafoukt, Zerhounia',
    'Toulal': 'Boujdi, Doha, Douar Bennaceur, El Fath, El Mountazah, Kasbat Toulal, Lahrouche, Riad Toulal, Tankibt, Toulal',
    'Zitoune': 'Diour Tazi, Jamaa Roua, Zitoune'
  },
  'Tanger': {
    'Beni Makada': 'Ahrarrine, Al Andalous, Al Anbar, Al Inaach, Al Majd, Al Mers, Al Mizane, Aouamaia, Badil, Beauséjour, Bendibane, Beni Makada, Beni Makada Kadima, Bhair Aouama, Bir Chifa, Bir El Ghazi, Bni Ouriaghel, Bni Saïd, Bni Touzine, Bouhout, Dhar Ahajam, Dhar Hmam, Dhar Jaidi, Dhar Kanfoud, El Hassani, El Kheir, El Mrabet, Ezzahara, Ganbouria, Gorziana, Hay El Hadad, Hjar Sfar, Jirrari, Les Rosiers, Mers Achenad, Quartier Ahlan, Quartier Hanae, Quartier Jamila, Quartier Karima, Quartier Soussi, Rgayae, Saada, Sidi Driss, Zemmouri, Zouitina',
    'Charf Mghogha': 'Ard Daoula, Azib Abekiou, Baie de Tanger, Bella Vista, Cap Malabata, Charf, Chjirat, City Center, Dar Tounsi, Drissia, Ghandouri, Hay Alia, Hay Benkirane, Hay Massouda, Hay Sourienne, Hay Zoufri, Khreb, Malabata, Mandar Jamil, Mernissi, Mghogha, Mirador, Mnar, Nzaha, Oued Sania, Place Maghreb Arabe, Playa Blanca, Plaza Toro, Quartier Amal, Sania, Tabchicha, Tanja Balia, Tingis',
    'Souani': 'Al Boughaz, Bassatine, Bir Chairi, Branes, Casabarata, Castilla, Hay Belair, Hay Mouadafine, Lalla Chafia, Mabrouka, Nargis, Place du Maroc, Souani',
    'Tanger Médina': 'Achakar, Ahammar, Aïn Hayani, Aïn Ktiouet, Ancienne Médina, Ba Kacem, Boubana, Bouarakia, Boukhalef, Branes Kadima, Californie, Centre-ville, Dradeb, Golf, Hay Al Farah, Hay Manar, Iberia, Jamaa Mokra, Jbel Kebir, Jbilat, Khandak Gour, Kherba, Koudiat Hadj Thami, Laazib, Laouina, Marina, Marshan, Mediouna, Mesnana, Mesterkhouch, Mghayer, Moujahidine, Msallah, Quartier Espagnol, Quartier Khousafat, Quartier La Plage, Rahrah, Rmilat, Satvillage, Sidi Amar, Sour El Meeguazine, Val Fleuri, Vieux Port, Ziaten'
  },
  'Témara': {
    'Aïn Atiq': 'Aïn Atiq, Douar Rkabiyine, Lotissement Essaada, Zone industrielle Aïn Atiq',
    'Harhoura': 'Contrebandiers, Douar Mnasra, Harhoura, Ibn Khaldoun, Miramar, Sables d\'Or, Sidi Abed, Val d\'Or',
    'Témara': 'Al Mandar Al Jamil, Centre-ville, Cité 9 Juillet, Fouarat, Guich Loudaya, Hay Al Atlas, Hay Al Mansour Eddahbi, Hay Alaouiyine, Hay Andalous, Hay Doukkala, Hay El Ghazali, Hay El Wifaq, Hay Ferdaous, Hay Hartia, Hay Ibn Rochd, Hay Ibn Sina, Hay Khiam, Hay Maghreb Al Arabi, Hay Nahda, Hay Sidi Amghar, Hay Skikina, Maamoura, Massira 1, Massira 2, Masrour 1, Oued Eddahab, Oulad Bouchiha, Oulad Mtaa, Quartier industriel, Riad Oulad Mtaa'
  }
}).map(([ville, arr]) => [ville, Object.fromEntries(Object.entries(arr).map(([a, l]) => [a, l.split(', ')]))]));
