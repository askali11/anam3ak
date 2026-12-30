// Quartiers par ville et par arrondissement.
// Sources principales : référentiels des prix immobiliers de la DGI (Casablanca 2016, Rabat 2015).
// Pour ajouter un quartier, l'écrire dans la ligne de son arrondissement, séparé par une virgule.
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
  }
}).map(([ville, arr]) => [ville, Object.fromEntries(Object.entries(arr).map(([a, l]) => [a, l.split(', ')]))]));
