import com.android.ide.common.vectordrawable.VdPreview;
import java.io.File;
import java.nio.file.Files;
import javax.imageio.ImageIO;

/** Draws Android VectorDrawables with the renderer from Google's own build tools. Arguments: size, then pairs of input.xml output.png. */
class VdRender {
    public static void main(String[] a) throws Exception {
        for (int i = 1; i < a.length; i += 2) {
            StringBuilder problems = new StringBuilder();
            var image = VdPreview.getPreviewFromVectorXml(VdPreview.TargetSize.createFromMaxDimension(Integer.parseInt(a[0])), Files.readString(new File(a[i]).toPath()), problems);
            if (image == null || problems.length() > 0) throw new IllegalStateException(a[i] + ": " + problems);
            ImageIO.write(image, "png", new File(a[i + 1]));
        }
    }
}
