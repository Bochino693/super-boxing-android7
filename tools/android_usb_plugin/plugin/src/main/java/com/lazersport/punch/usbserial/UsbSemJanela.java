package com.lazersport.punch.usbserial;

import android.content.Context;
import android.hardware.usb.UsbDevice;
import android.hardware.usb.UsbInterface;
import android.hardware.usb.UsbManager;
import android.os.Bundle;
import android.os.IBinder;

import java.io.File;
import java.io.InputStream;
import java.io.OutputStream;
import java.lang.reflect.Method;
import java.nio.charset.Charset;

/**
 * ARDUINO SEM JANELA (build 134).
 *
 * No Android, todo aparelho USB passa pelo servico USB do sistema: so ele
 * abre a porta e so ele decide quem pode usa-la. Um aplicativo comum nao
 * tem como "pular" esse servico - e por isso que existe a janela de
 * permissao. O que um aplicativo PODE fazer e pedir ao proprio servico
 * que de a permissao sem perguntar, quando tem autoridade para isso:
 *
 *  1. APLICATIVO DO SISTEMA (instalado em /system/priv-app): o Android da
 *     a ele a permissao MANAGE_USB e o jogo se libera sozinho, na hora.
 *  2. TV BOX COM ROOT (su liberado para aplicativos): um processo do jogo
 *     rodando como root pede ao servico USB a permissao para o jogo e
 *     ainda deixa o jogo como padrao do Arduino (o "Usar por padrao"),
 *     sem janela nenhuma.
 *
 * Nos dois casos o pedido vai para o MESMO servico que a janela usaria
 * (IUsbManager.grantDevicePermission e setDevicePackage) - nada de mexer
 * em arquivo do sistema nem em /dev. Sem nenhuma das duas autoridades,
 * nada aqui acontece e o jogo segue como antes (a janela, uma vez so).
 *
 * Esta classe nao depende do Godot: o metodo main() roda num processo
 * separado, como root, por `app_process` (o Java do proprio Android).
 */
public final class UsbSemJanela {

    /** Resposta do processo root, numa linha so. */
    static final String MARCA = "PUNCH_SEM_JANELA";

    /** Classe de aparelho USB "hub": nunca e o Arduino. */
    private static final int CLASSE_HUB = 9;

    /** Os mesmos fabricantes de res/xml/punch_usb_devices.xml. */
    private static final int[] FABRICANTES = {
        0x2341, // Arduino
        0x2A03, // Arduino.org
        0x1A86, // CH340/CH341
        0x0403, // FTDI
        0x10C4, // Silicon Labs CP210x
        0x067B, // Prolific PL2303
        0x4348, // WCH (CH340 antigo)
        0x1B4F, // SparkFun
        0x239A, // Adafruit
        0x16C0, // VOTI/clones
    };

    /** Onde o su costuma morar nas TV Box com root. */
    private static final String[] CAMINHOS_DO_SU = {
        "/system/xbin/su",
        "/system/bin/su",
        "/sbin/su",
        "/su/bin/su",
        "/system/sbin/su",
        "/vendor/bin/su",
        "/magisk/.core/bin/su",
        "/data/local/xbin/su",
        "/data/local/bin/su",
    };

    private static final Charset UTF8 = Charset.forName("UTF-8");

    private UsbSemJanela() {
    }

    // ------------------------------------------------------------ comum

    /** O servico USB do sistema (IUsbManager), por reflexao: e API oculta. */
    private static Object servicoUsb() throws Exception {
        Class<?> gerente = Class.forName("android.os.ServiceManager");
        IBinder binder = (IBinder) gerente.getMethod("getService", String.class).invoke(null, "usb");
        if (binder == null) throw new IllegalStateException("servico usb nao encontrado");
        Class<?> stub = Class.forName("android.hardware.usb.IUsbManager$Stub");
        return stub.getMethod("asInterface", IBinder.class).invoke(null, binder);
    }

    /** Arduino, conversor serial ou porta CDC: o que o jogo usa como serial. */
    static boolean eSerialDoJogo(UsbDevice d) {
        int vid = d.getVendorId();
        for (int f : FABRICANTES) {
            if (f == vid) return true;
        }
        if (d.getDeviceClass() == 2) return true;
        for (int i = 0; i < d.getInterfaceCount(); i++) {
            UsbInterface itf = d.getInterface(i);
            if (itf != null && itf.getInterfaceClass() == 2) return true;
        }
        return false;
    }

    /**
     * Da ao jogo (uid) a permissao de TODOS os aparelhos USB ligados (menos
     * hubs) e deixa o jogo como padrao dos aparelhos seriais. Precisa de
     * autoridade (root ou MANAGE_USB): sem ela o servico recusa com
     * SecurityException, que sobe para quem chamou.
     *
     * Permissao nao "prende" o aparelho: o teclado ou o pendrive continuam
     * do sistema; so passam a poder ser abertos tambem pelo jogo.
     */
    static int concederTudo(int uid, String pacote) throws Exception {
        Object usb = servicoUsb();
        Class<?> iUsb = Class.forName("android.hardware.usb.IUsbManager");
        Method lista = iUsb.getMethod("getDeviceList", Bundle.class);
        Method conceder = iUsb.getMethod("grantDevicePermission", UsbDevice.class, int.class);
        Method padrao = null;
        try {
            padrao = iUsb.getMethod("setDevicePackage", UsbDevice.class, String.class, int.class);
        } catch (Throwable semPadrao) {
            // Outra versao do Android: so a permissao ja resolve.
        }
        Bundle aparelhos = new Bundle();
        aparelhos.setClassLoader(UsbDevice.class.getClassLoader());
        lista.invoke(usb, aparelhos);
        int usuario = uid / 100000;
        int concedidos = 0;
        for (String chave : aparelhos.keySet()) {
            Object item = aparelhos.getParcelable(chave);
            if (!(item instanceof UsbDevice)) continue;
            UsbDevice d = (UsbDevice) item;
            if (d.getDeviceClass() == CLASSE_HUB) continue;
            conceder.invoke(usb, d, uid);
            concedidos++;
            if (padrao != null && eSerialDoJogo(d)) {
                try {
                    padrao.invoke(usb, d, pacote, usuario);
                } catch (Throwable ignorado) {
                    // O padrao e so um reforco para o proximo boot.
                }
            }
        }
        return concedidos;
    }

    // ------------------------------------------------- 1. app do sistema

    /**
     * Dentro do proprio jogo: so funciona se ele for aplicativo do sistema
     * (MANAGE_USB concedida). Num aplicativo comum o servico recusa na
     * hora e nada muda. Nunca abre janela.
     */
    static boolean peloSistema(Context ctx, UsbManager m, UsbDevice d) {
        try {
            concederTudo(android.os.Process.myUid(), ctx.getPackageName());
        } catch (Throwable semAutoridade) {
            return false;
        }
        try {
            return m.hasPermission(d);
        } catch (Throwable t) {
            return false;
        }
    }

    // ------------------------------------------------------- 2. com root

    /** O su que existe nesta TV Box, ou "su" (o do PATH) se nenhum aparecer. */
    private static String acharSu() {
        for (String caminho : CAMINHOS_DO_SU) {
            try {
                if (new File(caminho).exists()) return caminho;
            } catch (Throwable ignorado) {
            }
        }
        return "su";
    }

    private static String aspas(String s) {
        return "'" + s.replace("'", "'\\''") + "'";
    }

    /**
     * Roda o main() desta classe como root e espera a resposta (no maximo
     * esperaMs). Devolve "OK n" (n aparelhos liberados), "SEM_SU" (a TV
     * Box nao tem root para aplicativos) ou "ERRO ...".
     *
     * Chamar FORA da linha do jogo: pode levar alguns segundos (o Java do
     * Android sobe do zero) e, numa TV Box com SuperSU/Magisk, espera a
     * pessoa tocar "Permitir" na primeira vez.
     */
    static String comRaiz(Context ctx, long esperaMs) {
        String apk = ctx.getApplicationInfo().sourceDir;
        int uid = android.os.Process.myUid();
        String pacote = ctx.getPackageName();
        String roteiro = "export CLASSPATH=" + aspas(apk) + "\n"
                + "export ANDROID_DATA=${ANDROID_DATA:-/data}\n"
                + "export ANDROID_ROOT=${ANDROID_ROOT:-/system}\n"
                + "exec /system/bin/app_process /system/bin " + UsbSemJanela.class.getName()
                + " " + uid + " " + pacote + "\n";
        final Process processo;
        try {
            processo = new ProcessBuilder(acharSu()).redirectErrorStream(true).start();
        } catch (Throwable semSu) {
            return "SEM_SU";
        }
        final StringBuilder saida = new StringBuilder();
        Thread leitor = new Thread("PunchSemJanelaSaida") {
            @Override
            public void run() {
                byte[] buf = new byte[512];
                try {
                    InputStream in = processo.getInputStream();
                    int n;
                    while ((n = in.read(buf)) > 0) {
                        synchronized (saida) {
                            if (saida.length() < 4000) saida.append(new String(buf, 0, n, UTF8));
                        }
                    }
                } catch (Throwable ignorado) {
                }
            }
        };
        leitor.setDaemon(true);
        leitor.start();
        try {
            OutputStream out = processo.getOutputStream();
            out.write(roteiro.getBytes(UTF8));
            out.flush();
            out.close();
        } catch (Throwable recusou) {
            // O su fechou a entrada: recusou ou nao e um su de aplicativo.
        }
        long limite = System.currentTimeMillis() + esperaMs;
        Integer fim = null;
        while (fim == null && System.currentTimeMillis() < limite) {
            try {
                fim = processo.exitValue();
            } catch (IllegalThreadStateException aindaRodando) {
                try {
                    Thread.sleep(100);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                    break;
                }
            }
        }
        if (fim == null) {
            try {
                processo.destroy();
            } catch (Throwable ignorado) {
            }
        }
        try {
            leitor.join(800);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        String texto;
        synchronized (saida) {
            texto = saida.toString();
        }
        for (String linha : texto.split("\n")) {
            String limpa = linha.trim();
            if (limpa.startsWith(MARCA + " ")) return limpa.substring(MARCA.length() + 1);
        }
        if (fim == null) return "ERRO o root nao respondeu em " + (esperaMs / 1000) + " s";
        String resumo = texto.trim().replace('\n', ' ');
        if (resumo.length() > 160) resumo = resumo.substring(0, 160);
        return "ERRO su saiu com " + fim + (resumo.isEmpty() ? "" : ": " + resumo);
    }

    /**
     * O processo root: `app_process /system/bin <esta classe> <uid> <pacote>`.
     * Como root (uid 0) o servico USB aceita o pedido sem janela.
     */
    public static void main(String[] args) {
        String resposta;
        try {
            int uid = Integer.parseInt(args[0]);
            String pacote = args[1];
            resposta = "OK " + concederTudo(uid, pacote);
        } catch (Throwable t) {
            Throwable causa = t.getCause() != null ? t.getCause() : t;
            resposta = "ERRO " + causa.getClass().getSimpleName() + ": " + causa.getMessage();
        }
        System.out.println(MARCA + " " + resposta);
        System.out.flush();
        System.exit(0);
    }
}
