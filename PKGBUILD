# Maintainer: Steven <steven@example.com>
pkgname=hevywork
pkgver=3.0.0
pkgrel=10
pkgdesc="App de entrenamiento en Flutter con mapa muscular vectorial y sincronización Supabase"
arch=('x86_64')
url="https://github.com/tu-usuario/hevywork"
license=('MIT')
depends=('gtk3' 'libadwaita' 'sqlite' 'openssl')
makedepends=('flutter' 'cmake' 'ninja' 'clang')
options=(!strip)
source=("hevywork-$pkgver.tar.gz::file:///home/steven/Desktop/codigo/proyectos/hevywork/build/linux/x64/release/bundle"
        "hevywork.install")
sha256sums=('SKIP' 'SKIP')
install=hevywork.install

build() {
  # The binary is already built with embedded Supabase credentials
  cd "$srcdir"
}

package() {
  cd "$srcdir"
  
  # Install binary AND data directory together (Flutter expects data/ next to binary)
  install -dm755 "$pkgdir/usr/lib/hevywork"
  install -Dm755 "hevywork" "$pkgdir/usr/lib/hevywork/hevywork-bin"
  
  # Copy data directory next to binary (REQUIRED for Flutter asset loading)
  cp -r data "$pkgdir/usr/lib/hevywork/data"
  
  # Also keep a copy in /usr/share for desktop integration
  install -dm755 "$pkgdir/usr/share/hevywork"
  cp -r data/* "$pkgdir/usr/share/hevywork/"
  
  # Install libraries in lib/ subdirectory
  install -dm755 "$pkgdir/usr/lib/hevywork/lib"
  cp lib/libapp.so "$pkgdir/usr/lib/hevywork/lib/"
  cp lib/libflutter_linux_gtk.so "$pkgdir/usr/lib/hevywork/lib/"
  cp lib/libsqlite3.so "$pkgdir/usr/lib/hevywork/lib/"
  
  # Install plugin libraries in main lib directory
  cp lib/libapp_links_linux_plugin.so "$pkgdir/usr/lib/hevywork/"
  cp lib/libfile_selector_linux_plugin.so "$pkgdir/usr/lib/hevywork/"
  cp lib/libdartjni.so "$pkgdir/usr/lib/hevywork/"
  cp lib/liburl_launcher_linux_plugin.so "$pkgdir/usr/lib/hevywork/"
  
  # Create wrapper script that sets LD_LIBRARY_PATH
  install -Dm755 /dev/stdin "$pkgdir/usr/bin/hevywork" <<'EOF'
#!/bin/sh
export LD_LIBRARY_PATH="/usr/lib/hevywork:/usr/lib/hevywork/lib:${LD_LIBRARY_PATH}"
exec /usr/lib/hevywork/hevywork-bin "$@"
EOF
  
  # Install icon from flutter_assets (use the copy in /usr/share)
  ICON_SRC="data/flutter_assets/assets/images/logo.png"
  if [ -f "$ICON_SRC" ]; then
    install -Dm644 "$ICON_SRC" "$pkgdir/usr/share/icons/hicolor/512x512/apps/hevywork.png"
    for size in 16 24 32 48 64 128 256; do
      install -dm755 "$pkgdir/usr/share/icons/hicolor/${size}x${size}/apps"
      convert "$ICON_SRC" -resize ${size}x${size} \
        "$pkgdir/usr/share/icons/hicolor/${size}x${size}/apps/hevywork.png" 2>/dev/null || \
      cp "$ICON_SRC" "$pkgdir/usr/share/icons/hicolor/${size}x${size}/apps/hevywork.png"
    done
  fi
  
  # Create desktop entry
  install -Dm644 /dev/stdin "$pkgdir/usr/share/applications/hevywork.desktop" <<'EOF'
[Desktop Entry]
Name=HevyWork
Comment=App de entrenamiento con mapa muscular vectorial
Exec=hevywork
Icon=hevywork
Terminal=false
Type=Application
Categories=Utility;Sports;
StartupNotify=true
EOF
}