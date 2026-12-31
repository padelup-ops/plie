import Foundation

// Les marques et les modèles que Tacot sait reconnaître dans une annonce.
// `loose` : le nom du modèle suffit (« Qashqai »). Sinon la marque doit aussi figurer dans l'annonce (« 208 », « C3 »).

struct CarModel {
    let make: String
    let name: String
    let aliases: [String]
    let loose: Bool
}

enum Catalog {
    static let makes: [String: [String]] = [
        "Renault": ["renault"], "Dacia": ["dacia"], "Peugeot": ["peugeot"], "Citroën": ["citroen"], "DS": ["ds automobiles", "ds"],
        "Volkswagen": ["volkswagen", "vw"], "Audi": ["audi"], "BMW": ["bmw"], "Mercedes": ["mercedes", "mercedes-benz"], "Mini": ["mini"],
        "Toyota": ["toyota"], "Ford": ["ford"], "Opel": ["opel"], "Nissan": ["nissan"], "Fiat": ["fiat"], "Hyundai": ["hyundai"], "Kia": ["kia"],
        "Seat": ["seat"], "Skoda": ["skoda"], "Honda": ["honda"], "Mazda": ["mazda"], "Suzuki": ["suzuki"], "Volvo": ["volvo"], "Jeep": ["jeep"],
        "Land Rover": ["land rover", "range rover"], "Alfa Romeo": ["alfa romeo", "alfa"], "Smart": ["smart"], "Tesla": ["tesla"], "Lexus": ["lexus"],
        "MG": ["mg"], "Cupra": ["cupra"], "Porsche": ["porsche"], "Mitsubishi": ["mitsubishi"], "Jaguar": ["jaguar"],
    ]

    static let models: [CarModel] = {
        func m(_ make: String, loose: String = "", strict: String = "") -> [CarModel] {
            func parse(_ list: String, _ isLoose: Bool) -> [CarModel] {
                list.split(separator: ",").map { item in
                    let parts = item.split(separator: "=").map { String($0).trimmingCharacters(in: .whitespaces) }
                    let aliases = parts.count > 1 ? parts[1].split(separator: "/").map(String.init) : []
                    return CarModel(make: make, name: parts[0], aliases: [Reader.fold(parts[0])] + aliases, loose: isLoose)
                }
            }
            return parse(loose, true) + parse(strict, false)
        }
        return m("Renault", loose: "Clio,Captur,Mégane,Scénic,Kadjar,Twingo,Zoé,Koleos,Talisman,Laguna,Kangoo,Espace,Arkana,Austral", strict: "Trafic,Master,Modus")
            + m("Dacia", loose: "Sandero,Duster,Lodgy,Dokker,Jogger", strict: "Logan,Spring")
            + m("Peugeot", loose: "Rifter,Partner,RCZ", strict: "107,108,206,207,208,2008,307,308,3008,4008,5008,407,508,406,1007")
            + m("Citroën", loose: "Berlingo,Xsara Picasso,Jumpy", strict: "C1,C2,C3 Picasso,C3 Aircross,C3,C4 Picasso=c4 grand picasso/grand c4 picasso/c4 spacetourer,C4 Cactus,C4,C5 Aircross,C5")
            + m("DS", strict: "DS 3=ds3,DS 4=ds4,DS 5=ds5,DS 7=ds7")
            + m("Volkswagen", loose: "Tiguan,Passat,Touran,T-Roc=t roc/troc,T-Cross=t cross,Touareg,Sharan,Scirocco,Jetta", strict: "Golf,Polo,Up!=up,Caddy,Arteon,ID.3=id3/id 3")
            + m("Audi", strict: "A1,A3,A4,A5,A6,A7,Q2,Q3,Q5,Q7,TT")
            + m("BMW", strict: "Série 1=serie 1/114d/114i/116d/116i/118d/118i/120d/120i/125d/125i,Série 2=serie 2/214d/216d/216i/218d/218i/220d,Série 3=serie 3/316d/316i/318d/318i/320d/320i/325d/330d/330e,Série 4=serie 4/418d/420d/420i/430d,Série 5=serie 5/518d/520d/520i/525d/530d,X1,X2,X3,X4,X5")
            + m("Mercedes", loose: "Classe A,Classe B,Classe C,Classe E", strict: "Classe A=a180/a 180/a160/a 160/a200/a 200,Classe B=b180/b 180/b200/b 200,Classe C=c180/c 180/c200/c 200/c220/c 220,Classe E=e200/e 200/e220/e 220,GLA,GLB,GLC,CLA")
            + m("Mini", loose: "Countryman,Cooper / One=mini cooper/mini one/cooper s/cooper d", strict: "Clubman")
            + m("Toyota", loose: "Yaris,Auris,Corolla,C-HR=chr/c hr,Aygo,RAV4=rav 4,Prius,Avensis,Verso")
            + m("Ford", loose: "Fiesta,Mondeo,Kuga,EcoSport=eco sport,C-Max=c max/cmax,S-Max=s max/smax,B-Max=b max/bmax,Galaxy", strict: "Focus,Puma,Ka+=ka,Ka,Transit")
            + m("Opel", loose: "Corsa,Astra,Mokka,Insignia,Meriva,Zafira,Crossland,Grandland", strict: "Adam,Karl,Combo")
            + m("Nissan", loose: "Qashqai=qashqaï/quashqai/qasqhai/qashquai,Juke,Micra,X-Trail=xtrail/x trail,Navara", strict: "Note,Leaf,Pulsar")
            + m("Fiat", loose: "500X=500 x,500L=500 l", strict: "500,Panda,Punto,Tipo,Doblo,Scudo")
            + m("Hyundai", loose: "Tucson,ix35,i10,i20,i30,Santa Fe", strict: "Kona,Ioniq")
            + m("Kia", loose: "Picanto,Sportage,Ceed=cee'd/cee d,Stonic,Niro,Sorento", strict: "Rio,Venga,Soul")
            + m("Seat", loose: "Ibiza,Ateca,Arona,Alhambra,Altea", strict: "Leon,Mii")
            + m("Skoda", loose: "Fabia,Octavia,Karoq,Kodiaq,Yeti,Kamiq,Scala", strict: "Superb")
            + m("Honda", loose: "Civic,CR-V=crv/cr v,HR-V=hrv/hr v", strict: "Jazz")
            + m("Mazda", loose: "CX-3=cx3/cx 3,CX-5=cx5/cx 5", strict: "2=mazda 2/mazda2,3=mazda 3/mazda3,6=mazda 6/mazda6")
            + m("Suzuki", loose: "Vitara,S-Cross", strict: "Swift,Ignis")
            + m("Volvo", loose: "XC40=xc 40,XC60=xc 60,XC90=xc 90", strict: "V40,V60")
            + m("Jeep", loose: "Renegade", strict: "Compass")
            + m("Land Rover", loose: "Range Rover Evoque=evoque,Discovery Sport")
            + m("Alfa Romeo", loose: "Giulietta,MiTo", strict: "Giulia,Stelvio")
            + m("Smart", loose: "Fortwo", strict: "Forfour")
            + m("Tesla", strict: "Model 3,Model Y,Model S")
            + m("MG", strict: "ZS,MG4=4,HS")
    }()
}
