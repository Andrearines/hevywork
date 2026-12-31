# Maintainer: Steven <steven@example.com>
pkgname=hevywork
pkgver=3.0.0
pkgrel=1
pkgdesc="App de entrenamiento en Flutter con mapa muscular vectorial y sincronización Supabase"
arch=('x86_64')
url="https://github.com/tu-usuario/hevywork"
license=('MIT')
depends=('gtk3' 'libadwaita' 'sqlite' 'openssl')
makedepends=('flutter' 'cmake' 'ninja' 'clang')
options=(!strip)
source=("hevywork-$pkgver.tar.gz::file:///home/steven/Desktop/codigo/proyectos/hevywork/build/linux/x64/release/bundle")
sha256sums=('SKIP')

build() {
  # The binary is already built, we just need to package it
  cd "$srcdir"
}

package() {
  cd "$srcdir"
  
  # Install binary
  install -Dm755 "hevywork" "$pkgdir/usr/bin/hevywork"
  
  # Install data directory (assets, fonts, etc.)
  install -dm755 "$pkgdir/usr/share/hevywork"
  cp -r data/* "$pkgdir/usr/share/hevywork/"
  
  # Install libraries
  install -dm755 "$pkgdir/usr/lib/hevywork"
  cp -r lib/* "$pkgdir/usr/lib/hevywork/"
  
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
  
  # Install icon (if available)
  # install -Dm644 "assets/images/logo.png" "$pkgdir/usr/share/icons/hicolor/256x256/apps/hevywork.png"
}