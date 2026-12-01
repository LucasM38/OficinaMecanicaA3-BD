package oficina;

import java.awt.*;
import java.awt.event.InputEvent;
import java.awt.event.KeyEvent;
import java.awt.image.BufferedImage;
import java.io.File;
import javax.imageio.ImageIO;

/** Dirige as caixas JOptionPane com java.awt.Robot (use sob Xvfb) e salva capturas de tela. */
public class UiSmoke {
    static Robot r;
    static void espera(int ms) throws Exception { Thread.sleep(ms); }
    static void tecla(int k) throws Exception { r.keyPress(k); r.keyRelease(k); espera(150); }
    static void digita(String s) throws Exception {
        for (char c : s.toCharArray()) {
            int k = KeyEvent.getExtendedKeyCodeForChar(c);
            tecla(k);
        }
    }
    static void clica(int x, int y) throws Exception {
        r.mouseMove(x, y); espera(200);
        r.mousePress(InputEvent.BUTTON1_DOWN_MASK); r.mouseRelease(InputEvent.BUTTON1_DOWN_MASK); espera(300);
    }
    static void foto(String nome) throws Exception {
        BufferedImage img = r.createScreenCapture(new Rectangle(Toolkit.getDefaultToolkit().getScreenSize()));
        ImageIO.write(img, "png", new File("/tmp/" + nome + ".png"));
    }
    public static void main(String[] a) throws Exception {
        r = new Robot();
        Thread t = new Thread(() -> OficinaApp.iniciar());
        t.start();
        espera(2500); foto("ui1_conexao"); clica(512, 396); // botão OK
        espera(1200); foto("ui2_menu");
        clica(535, 341); tecla(KeyEvent.VK_DOWN); tecla(KeyEvent.VK_ENTER); // abre lista, escolhe "2 - Abrir OS"
        clica(477, 374);                                                    // OK
        espera(800); clica(535, 341); digita("GHI2J34"); tecla(KeyEvent.VK_ENTER);
        espera(800); clica(535, 341); digita("4");       tecla(KeyEvent.VK_ENTER);   // mecânico 4 está inativo
        espera(800); clica(535, 341); digita("40000");   tecla(KeyEvent.VK_ENTER);
        espera(1500); foto("ui3_erro_negocio"); tecla(KeyEvent.VK_ENTER);
        espera(1000); foto("ui4_volta_menu");
        t.join(5000);
        System.out.println("fim; thread viva=" + t.isAlive());
        System.exit(0);
    }
}
