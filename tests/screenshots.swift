
app.setActivationPolicy(.accessory)
Store.shared.c = Config().applying("motion", saved:[:])
Store.shared.c.clicks = true
Store.shared.c.dragHighlight = true
Store.shared.saved = [:]
func capture(_ appearance: NSAppearance.Name, _ name:String) {
    let root = Palette().environment(\.controlActiveState,.key).background(Color(nsColor:.windowBackgroundColor)).clipShape(RoundedRectangle(cornerRadius:18))
    let host = NSHostingView(rootView:root)
    let w=FloatingWindow(contentRect:NSRect(origin:NSPoint(x:-20000,y:-20000),size:host.fittingSize),styleMask:.borderless,backing:.buffered,defer:false)
    w.appearance=NSAppearance(named:appearance)
    w.backgroundColor = .clear;w.isOpaque=false
    w.contentView=host
    w.makeKeyAndOrderFront(nil)
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let b = host.bounds
    guard let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(b.width*2),pixelsHigh:Int(b.height*2),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0) else {fatalError()}
    rep.size=b.size
    host.cacheDisplay(in:b,to:rep)
    let url=URL(fileURLWithPath:"docs/"+name+".png")
    try! rep.representation(using:.png,properties:[:])!.write(to:url)
    w.orderOut(nil)
}
capture(.darkAqua,"palette-dark")
capture(.aqua,"palette-light")
