"""Poe o plugin PunchSerialSeguro (Arduino, Java) DENTRO de
android/plugins/PunchUsbSerial-release.aar, ao lado do PunchUsbSerial
(camera, Kotlin).

    python tools/android_usb_plugin/serial_seguro/incluir_serial_seguro.py ANDROID_JAR GODOT_LIB_JAR

ANDROID_JAR: android.jar do SDK (qualquer API >= 24; android-all 7.1 serve).
GODOT_LIB_JAR: classes.jar de dentro do godot-lib.release.aar do Godot 3.6.2.
stubs/ tem so as assinaturas de usb-serial-for-android 3.11.0 para compilar
(conferidas com as que o plugin Kotlin usa); a biblioteca de verdade entra no
APK pela dependencia do .gdap.

Os .java ficam em plugin/src/main/java (junto do Kotlin): quem recompilar o
plugin inteiro com RECOMPILAR_PLUGIN_USB.bat tambem os leva.

BUILD 134 - ARDUINO SEM JANELA:
  - entra tambem o UsbSemJanela.java (libera o Arduino sem janela quando o
    jogo e aplicativo do sistema ou a TV Box tem root);
  - o manifesto do .aar ganha o pedido de MANAGE_USB (so vale como app do
    sistema) e confere o android:directBootAware="true" da
    UsbAttachActivity (vem da build 133; o "Usar por padrao" passa a valer
    no boot do Android 7.1).
Rodar de novo nao duplica nada.
"""
from pathlib import Path
import os
import re
import subprocess
import sys
import tempfile
import zipfile

AQUI = Path(__file__).resolve().parent
RAIZ = AQUI.parents[2]
AAR = RAIZ / "android" / "plugins" / "PunchUsbSerial-release.aar"
PACOTE = AQUI.parent / "plugin" / "src" / "main" / "java" / "com" / "lazersport" / "punch" / "usbserial"
FONTES = [PACOTE / "PunchSerialSeguro.java", PACOTE / "UsbSemJanela.java"]
# Classes trocadas no classes.jar (a classe e as internas dela, Nome$1...).
CLASSES = ["com/lazersport/punch/usbserial/PunchSerialSeguro",
           "com/lazersport/punch/usbserial/UsbSemJanela"]
META = ('        <meta-data\n'
        '            android:name="org.godotengine.plugin.v1.PunchSerialSeguro"\n'
        '            android:value="com.lazersport.punch.usbserial.PunchSerialSeguro" />\n')
PERMISSAO_USB = ('    <uses-permission\n'
                 '        android:name="android.permission.MANAGE_USB"\n'
                 '        tools:ignore="ProtectedPermissions" />\n')
ATIVIDADE = 'android:name="com.lazersport.punch.usbserial.UsbAttachActivity"'


def e_da_classe(nome: str) -> bool:
    for c in CLASSES:
        if nome == c + ".class" or nome.startswith(c + "$"):
            return True
    return False


def ajustar_manifesto(texto: str) -> str:
    if "org.godotengine.plugin.v1.PunchSerialSeguro" not in texto:
        texto = re.sub(r"(\s*)</application>", "\n" + META + r"\1</application>", texto, count=1)
    if "xmlns:tools=" not in texto:
        texto = texto.replace('xmlns:android="http://schemas.android.com/apk/res/android"',
                              'xmlns:android="http://schemas.android.com/apk/res/android"\n'
                              '    xmlns:tools="http://schemas.android.com/tools"', 1)
    if "android.permission.MANAGE_USB" not in texto:
        # O manifesto do .aar mistura fins de linha (CRLF e LF): aceita os dois.
        texto = re.sub(r'(<uses-permission android:name="android.permission.CAMERA" />\r?\n)',
                       r"\1" + PERMISSAO_USB, texto, count=1)
        if "android.permission.MANAGE_USB" not in texto:
            sys.exit("Nao achei onde por o MANAGE_USB no manifesto do .aar")
    # A atividade do encaixe USB vista tambem no boot (antes de destravar o usuario).
    inicio = texto.find(ATIVIDADE)
    if inicio < 0:
        sys.exit("A UsbAttachActivity sumiu do manifesto do .aar")
    abre = texto.rfind("<activity", 0, inicio)
    fecha = texto.find(">", inicio)
    tag = texto[abre:fecha]
    if "android:directBootAware" not in tag:
        nova = tag.replace(ATIVIDADE, ATIVIDADE + '\n            android:directBootAware="true"', 1)
        texto = texto[:abre] + nova + texto[fecha:]
    return texto


def main(android_jar: str, godot_jar: str) -> None:
    sep = os.pathsep
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        stubs_out, out = tmp / "stubs", tmp / "out"
        stubs_out.mkdir()
        out.mkdir()
        subprocess.run(["javac", "--release", "8", "-nowarn", "-d", str(stubs_out), "-cp", android_jar]
                       + [str(p) for p in (AQUI / "stubs").rglob("*.java")], check=True)
        subprocess.run(["javac", "--release", "8", "-Xlint:-options", "-encoding", "UTF-8", "-d", str(out),
                        "-cp", sep.join([android_jar, godot_jar, str(stubs_out)])]
                       + [str(f) for f in FONTES], check=True)
        novas = {p.relative_to(out).as_posix(): p.read_bytes() for p in out.rglob("*.class")}
        with zipfile.ZipFile(AAR) as z:
            itens = {i.filename: z.read(i.filename) for i in z.infolist() if not i.is_dir()}
        antigo = tmp / "classes_antigo.jar"
        antigo.write_bytes(itens["classes.jar"])
        novo = tmp / "classes.jar"
        with zipfile.ZipFile(antigo) as zi, zipfile.ZipFile(novo, "w", zipfile.ZIP_DEFLATED) as zo:
            for i in zi.infolist():
                if i.is_dir() or e_da_classe(i.filename):
                    continue
                zo.writestr(i, zi.read(i.filename))
            for nome, dados in sorted(novas.items()):
                zo.writestr(nome, dados)
        itens["classes.jar"] = novo.read_bytes()
        manifesto = itens["AndroidManifest.xml"].decode("utf-8")
        itens["AndroidManifest.xml"] = ajustar_manifesto(manifesto).encode("utf-8")
        with zipfile.ZipFile(AAR, "w", zipfile.ZIP_DEFLATED) as z:
            for nome, dados in itens.items():
                z.writestr(nome, dados)
    print("PunchSerialSeguro + UsbSemJanela no", AAR, ":", ", ".join(sorted(novas)))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
