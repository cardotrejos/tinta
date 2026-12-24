import Foundation
import CoreGraphics
import TintaPaper

/// Original short texts. One plate per local day, with a 06:00 changeover.
public enum Almanac {
    public struct Entry: Sendable {
        public let name: String
        public let line: String
        let plate: Int
        init(_ name: String, _ line: String, _ plate: Int) {
            self.name = name
            self.line = line
            self.plate = plate
        }
    }
    public static let entries: [Entry] = [
        .init("Cordillera", "Hoy basta con llegar hasta la próxima curva.", 0),
        .init("Lado A", "Deja que suene una canción entera.", 1),
        .init("Café de casa", "Que la primera pausa sea antes de tener prisa.", 2),
        .init("Mar abierto", "Hasta el faro se toma un descanso entre destellos.", 3),
        .init("En vuelo", "Cambia de altura para ver otro camino.", 4),
        .init("Patio interior", "Riega lo que quieres seguir viendo crecer.", 5),
        .init("Órbita", "Una pregunta pequeña puede ocupar todo el cielo.", 6),
        .init("Puerto", "Deja un rato libre, por si llega una idea.", 7),
        .init("Vuelta al valle", "Mira cuánto queda atrás cuando te das la vuelta.", 0),
        .init("Aguja", "Empieza por el compás que sí te sale.", 1),
        .init("Sobremesa", "Hay conversaciones que merecen otro café.", 2),
        .init("Marea alta", "Vuelve a mirar. El agua ya cambió de dibujo.", 3),
        .init("Aire de río", "Abre la ventana y escucha qué día hace.", 4),
        .init("Brote", "Lo que crece despacio también cambia de tamaño.", 5),
        .init("Luna nueva", "Apaga una luz y aparecerán otras.", 6),
        .init("La orilla", "Suelta un pendiente antes de subir otro a bordo.", 7),
        .init("Páramo", "Hay mañanas en las que el camino se hace de a pasos.", 0),
        .init("Surco", "Guarda ese sonido raro. Tal vez ahí empieza el ritmo.", 1),
        .init("Ventana", "Haz una cosa con las dos manos.", 2),
        .init("Costa", "Elige un punto al que volver cuando suba el ruido.", 3),
        .init("Migración", "Prueba una ruta distinta para volver a casa.", 4),
        .init("Raíces", "Hoy toca cuidar algo que ya empezaste.", 5),
        .init("Anillos", "Haz espacio para una idea que todavía no entiendes.", 6),
        .init("Viento sur", "Un poco de viento alcanza si despliegas la vela.", 7),
        .init("Primera luz", "Antes de correr, elige la montaña.", 0),
        .init("Lado B", "Dale otra vuelta a lo que dejaste a medias.", 1),
        .init("La mesa", "Deja el teléfono lejos y el café cerca.", 2),
        .init("Noche clara", "Una sola señal puede bastar para orientarte.", 3),
        .init("El salto", "El primer intento también cuenta como avance.", 4),
        .init("Jardín de tinta", "Una hoja nueva es una buena noticia.", 5),
        .init("Eclipse", "Date cinco minutos para mirar algo sin medirlo.", 6),
        .init("Regreso", "Deja listo el primer paso de mañana.", 7)
    ]
    public static func wrap(_ i: Int) -> Int {
        let n = entries.count
        return ((i % n) + n) % n
    }
    public static func index(at date: Date = Date(), zone: TimeZone = .current) -> Int {
        Int(paper_plate(paper_day(Update.localSeconds(date, zone: zone))))
    }
}

private struct Grain {
    var state: UInt32
    mutating func unit() -> CGFloat {
        state = state &* 1664525 &+ 1013904223
        return CGFloat(state >> 8) / 16777216
    }
    mutating func span(_ n: CGFloat) -> CGFloat { unit() * n }
}

extension Sheet {
    func printScene(_ scene: Scene, _ profile: Profile) throws {
        let entry = Almanac.entries[scene.edition]
        let v = scene.edition / 8
        var grain = Grain(state: UInt32(scene.edition * 912 + 7141))
        let red: Ink = profile == .color ? .red : (profile == .gray ? .gray(105) : .black)
        let gold: Ink = profile == .color ? .yellow : (profile == .gray ? .gray(197) : .white)
        let sun: Ink = v % 2 == 0 ? red : gold
        let sky: Ink = v % 2 == 0 ? gold : red
        c.saveGState()
        c.clip(to: CGRect(x:0,y:0,width:400,height:183))
        if v == 1 || v == 2 { c.translateBy(x:400,y:0); c.scaleBy(x:-1,y:1) }
        switch entry.plate {
        case 0: peaks(&grain, sun, sky, v)
        case 1: record(&grain, red, gold, v)
        case 2: coffee(&grain, red, gold, v)
        case 3: coast(&grain, sun, sky, v)
        case 4: bird(&grain, red, gold, v)
        case 5: garden(&grain, red, gold, v)
        case 6: orbit(&grain, red, gold, v)
        default: boats(&grain, sun, sky, v)
        }
        // A sparse paper grain keeps large pigment fields lively without gray antialiasing.
        for _ in 0..<760 {
            let x = floor(grain.span(400)), y = floor(grain.span(183))
            fill(x,y,grain.unit() > 0.92 ? 2:1,1, grain.unit() > 0.35 ? .white : .black)
        }
        c.restoreGState()
        fill(0,183,400,2,.black)
        circle(20,202,5,red)
        try fitted(scene.title.uppercased(),32,207,270,13,10,"Menlo-Bold")
        let serial = String(format:"%02d / %02d",scene.edition+1,Almanac.entries.count)
        lineText(serial,322,207,13,"Menlo-Bold")
        try paragraph(scene.body,in:CGRect(x:16,y:211,width:368,height:82),size:26,minimum:16,font:"Georgia-Bold")
    }

    private func gull(_ x: CGFloat,_ y: CGFloat,_ s: CGFloat,_ ink: Ink) {
        polygon([(x-11*s,y-3*s),(x-5*s,y-3*s),(x,y),(x+5*s,y-4*s),
                 (x+11*s,y-5*s),(x+6*s,y-2*s),(x,y+4*s),(x-5*s,y)],ink)
    }
    private func peaks(_ g: inout Grain,_ sun: Ink,_ sky: Ink,_ v: Int) {
        fill(0,0,400,185,sky)
        let sx = 268 - CGFloat(v)*15
        circle(sx,75,64,sun)
        for j in 0..<6 {
            let y = 71+CGFloat(j*8)
            fill(sx-65,y,130,CGFloat(j%3+1),sky)
        }
        for _ in 0..<13 {
            let x=g.span(180)-30, y=g.span(72)+9
            fill(x,y,g.span(63)+10,2,.white)
        }
        for i in 0..<4 { gull(37+CGFloat(i*28), 42+g.span(19), 0.72+g.span(0.52), .black) }
        for layer in 0..<3 {
            let base = CGFloat(75+layer*34)
            let ink: Ink = layer == 0 ? .white : (layer == 1 ? sun : .black)
            var last = base
            var crest: [CGFloat] = []
            for x in 0..<400 {
                let t = CGFloat(x)
                let phase = (t+CGFloat(49*layer+v*18))/45
                let ripple = sin(phase)*20 + sin(phase*2.7)*9 + cos(phase*4.1)*6
                last = last*0.80 + (base+ripple)*0.20 + g.span(4)-2
                crest.append(last.rounded())
                fill(t,last.rounded(),1,200,ink)
            }
            for _ in 0..<420 {
                let x = Int(g.span(400)), y = crest[x] + 3 + g.span(25)
                let length = 2+g.span(9)
                stroke([(CGFloat(x),y),(CGFloat(x)-length,y+length*0.86)],1,
                       layer == 0 ? .black : (layer == 1 ? .white : sky))
            }
        }
        // Two near ridgelines and a footpath cut in white.
        polygon([(0,122),(35,137),(86,148),(126,167),(211,184),(0,184)],.black)
        polygon([(400,121),(351,148),(271,165),(213,184),(400,184)],.black)
        for x in stride(from:0, through:400, by:7) where x < 109 || x > 311 {
            let y = 132+CGFloat(min(x,400-x))*0.41
            let h = 8+g.span(27)
            polygon([(CGFloat(x)-5,y+5),(CGFloat(x),y-h),(CGFloat(x)+5,y+5)],.black)
        }
    }

    private func record(_ g: inout Grain,_ red: Ink,_ gold: Ink,_ v: Int) {
        let ink = v.isMultiple(of:2) ? gold : red
        fill(0,0,400,185,ink)
        let x = 145+CGFloat(v*11), y: CGFloat = 96
        for i in 0..<24 { fill(308,CGFloat(i*9),95,3,.black) }
        circle(x,y,141,.black)
        for r in stride(from:132, through:54, by:-5) {
            c.setLineWidth(1)
            c.setStrokeColor((r%2 == 0 ? Ink.white : ink).color)
            for a in [0.4,3.5] {
                c.beginPath()
                c.addArc(center: CGPoint(x:x,y:y),radius:CGFloat(r),startAngle:a,endAngle:a+0.72+g.span(0.16),clockwise:false)
                c.strokePath()
            }
        }
        circle(x,y,50,.white)
        circle(x,y,46,v%2 == 0 ? red : gold)
        for i in 0..<6 { fill(x-22,y-29+CGFloat(i*3),44,1,.black) }
        circle(x,y,7,.black)
        circle(x,y,3,.white)
        circle(347,28,30,.white)
        circle(347,28,22,.black)
        circle(347,28,11,red)
        let end: CGFloat = 241+CGFloat(v*4)
        let arm: [(CGFloat,CGFloat)] = [(347,28),(313,114),(end,146)]
        stroke(arm,16,.black)
        stroke(arm,8,.white)
        polygon([(end-24,141),(end+4,130),(end+16,153),(end-13,165)],.white)
        stroke([(end-15,146),(end+3,139)],4,.black)
    }

    private func coffee(_ g: inout Grain,_ red: Ink,_ gold: Ink,_ v: Int) {
        fill(0,0,400,185,v%2 == 0 ? gold : red)
        for i in 0..<16 { fill(CGFloat(i*25),0,2,126,.black) }
        fill(0,122,400,65,.white)
        for i in 0..<10 {
            for j in 0..<3 where (i+j)%2 == 0 {
                fill(CGFloat(i*44-12),CGFloat(j*22+122),44,22,red)
            }
        }
        ellipse(182,151,138,23,.black)
        ellipse(189,144,122,19,.white)
        ellipse(276,105,45,36,.black)
        ellipse(277,105,29,22,gold)
        ellipse(277,105,21,15,.black)
        let cup: Ink = v%2 == 0 ? red : .white
        polygon([(97,66),(270,66),(256,130),(234,148),(135,148),(110,129)],.black)
        polygon([(105,71),(262,71),(249,126),(230,141),(139,141),(117,125)],cup)
        ellipse(184,67,87,22,.black)
        ellipse(184,67,82,18,.white)
        ellipse(184,70,75,13,.black)
        ellipse(153,69,25,3,gold)
        fill(130,98,8,26,.white)
        for k in 0..<3 {
            let x: CGFloat = 144+CGFloat(k*36)
            var p: [(CGFloat,CGFloat)] = []
            for j in 0..<51 { p.append((x + sin(CGFloat(j)/7+CGFloat(v))*6,CGFloat(j)-7)) }
            stroke(p,11,.black)
            stroke(p,6,.white)
        }
        for _ in 0..<6 {
            let x: CGFloat = 317+g.span(74), y = 131+g.span(43)
            ellipse(x,y,11,7,.black)
            stroke([(x-7,y-2),(x+5,y+2)],1,.white)
        }
    }

    private func waves(_ g: inout Grain, _ tint: Ink, start: Int = 126) {
        fill(0,CGFloat(start),400,190,.black)
        for j in 0..<7 {
            for _ in 0..<19 {
                let x = g.span(430)-30, y = CGFloat(j*9+start)+g.span(4)
                fill(x,y,g.span(41)+5,1+g.span(2),j%2 == 0 ? .white : tint)
            }
        }
    }
    private func coast(_ g: inout Grain,_ sun: Ink,_ sky: Ink,_ v: Int) {
        fill(0,0,400,185,v < 2 ? sky : .black)
        circle(277,80,66,sun)
        polygon([(100,38),(400,6),(400,56)],.white)
        waves(&g,sky,start:119)
        polygon([(0,126),(50,112),(105,106),(146,123),(195,153),(211,183),(0,183)],.black)
        for _ in 0..<68 {
            let x=g.span(165), y=129+g.span(50)
            stroke([(x,y),(x+9,y-5)],1,.white)
        }
        polygon([(69,121),(83,44),(111,44),(130,121)],.black)
        polygon([(76,116),(87,46),(107,46),(122,116)],.white)
        polygon([(85,59),(109,48),(113,66),(81,80)],sun)
        polygon([(79,88),(115,73),(118,90),(77,105)],sun)
        fill(72,42,51,6,.black)
        fill(81,23,32,22,.black)
        fill(86,26,22,13,sky)
        polygon([(74,23),(97,8),(120,23)],.black)
        fill(93,100,9,16,.black)
        for i in 0..<4 { gull(166+CGFloat(i*33),63+g.span(43),0.8+g.span(0.56),v<2 ? .black : .white) }
    }

    private func bird(_ g: inout Grain,_ red: Ink,_ gold: Ink,_ v: Int) {
        fill(0,0,400,185,v%2 == 0 ? gold : .white)
        circle(116,105,92,red)
        for _ in 0..<50 { fill(g.span(385),g.span(183),g.span(34),1,.white) }
        // Swallow, cut from black paper.
        polygon([(65,127),(145,117),(198,86),(164,4),(207,30),(249,77),(272,74),
                 (293,84),(325,83),(294,94),(268,107),(228,115),(164,169),(181,124),
                 (147,129),(65,169),(111,131)],.black)
        polygon([(143,118),(214,92),(272,93),(253,103),(195,110)],.white)
        polygon([(212,39),(241,77),(209,59),(177,17)],.white)
        polygon([(226,85),(248,78),(267,88)],red)
        circle(277,83,3,.white)
        for j in 0..<5 { gull(325+g.span(65),15+CGFloat(j*35),g.span(0.9)+0.55,.black) }
        for j in 0..<12 { stroke([(8,CGFloat(182-j*3)),(67,CGFloat(134-j*3))],1,.black) }
    }

    private func garden(_ g: inout Grain,_ red: Ink,_ gold: Ink,_ v: Int) {
        fill(0,0,400,185,v%2 == 0 ? .white : gold)
        circle(221,97,81,red)
        for i in 0..<13 {
            let x = CGFloat(i*38)-14, y = g.span(110)-16
            let dx = g.span(80)-40
            stroke([(x,190),(x+dx,y+30)],4,.black)
            for j in 0..<4 {
                c.saveGState()
                c.translateBy(x:x + dx * (1-CGFloat(j)/5),y:y+CGFloat(j*43))
                c.rotate(by:CGFloat(j%2 == 0 ? -1:1) * (0.7+g.span(0.5)))
                ellipse(0,0,17,38,.black)
                stroke([(0,-30),(0,37)],2,.white)
                for k in -2...2 {
                    let sy = CGFloat(k*9)
                    stroke([(-11,sy-10),(0,sy),(11,sy-10)],1,j%2 == 0 ? gold : .white)
                }
                c.restoreGState()
            }
        }
    }
    private func orbit(_ g: inout Grain,_ red: Ink,_ gold: Ink,_ v: Int) {
        fill(0,0,400,185,.black)
        for _ in 0..<113 {
            let x=g.span(400), y=g.span(185)
            circle(x,y,g.span(1.6)+0.5,.white)
            if g.unit()<0.1 { fill(x-6,y,13,1,gold); fill(x,y-6,1,13,gold) }
        }
        c.saveGState()
        c.translateBy(x:198,y:92)
        c.rotate(by:-0.24-CGFloat(v)*0.04)
        ellipse(0,0,174,38,.white)
        ellipse(0,0,164,32,.black)
        ellipse(0,0,153,27,gold)
        ellipse(0,0,132,22,.black)
        circle(0,0,77,red)
        c.saveGState()
        c.addEllipse(in:CGRect(x:-77,y:-77,width:154,height:154)); c.clip()
        for i in 0..<12 { fill(-85,CGFloat(i*6-68),170,CGFloat(i%4+1),gold) }
        c.restoreGState()
        c.clip(to:CGRect(x:-178,y:0,width:356,height:43))
        ellipse(0,0,174,38,.white)
        ellipse(0,0,164,32,.black)
        ellipse(0,0,153,27,gold)
        ellipse(0,0,125,18,red)
        c.restoreGState()
        circle(322,38,20,gold)
    }
    private func boats(_ g: inout Grain,_ sun: Ink,_ sky: Ink,_ v: Int) {
        fill(0,0,400,185,sky)
        circle(121,87,65,sun)
        for i in 0..<6 {
            let y = CGFloat(87+i*7)
            fill(48,y,149,CGFloat(i%3+1),sky)
        }
        waves(&g,sky,start:125)
        for idx in 0..<2 {
            c.saveGState()
            c.translateBy(x:idx == 0 ? 119 : 265,y:idx == 0 ? 142:161)
            if idx == 0 { c.scaleBy(x:0.49,y:0.49) }
            polygon([(-85,-20),(80,-20),(49,0),(-60,0)],.black)
            fill(-59,-13,110,4,.white)
            fill(-1,-144,4,126,.black)
            polygon([(-7,-140),(-7,-27),(-86,-27)],.white)
            polygon([(6,-118),(6,-27),(65,-27)],.black)
            polygon([(6,-99),(6,-51),(37,-51)],sun)
            polygon([(3,-143),(39,-134),(3,-127)],.black)
            c.restoreGState()
        }
        for _ in 0..<4 { gull(34+g.span(141),g.span(40)+12,0.8+g.span(0.6),.black) }
    }
}
