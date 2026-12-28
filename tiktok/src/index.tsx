import { Composition, registerRoot } from "remotion";
import { Film, type FilmProps } from "./Film";
import { aerer, calerPlans } from "./texte";
import { VIDEO } from "./theme";

const Racine: React.FC = () => (
  <Composition
    id="Film"
    component={Film}
    width={VIDEO.width}
    height={VIDEO.height}
    fps={VIDEO.fps}
    durationInFrames={30}
    defaultProps={{ nom: "", video: null, voix: null } as FilmProps}
    calculateMetadata={({ props }) => ({
      // La durée vient de la voix : du début au dernier mot, plus un court temps pour lire l'appel à s'abonner.
      durationInFrames: props.video && props.voix ? Math.ceil(calerPlans(props.video.scenes, aerer(props.voix.scenes).scenes).duree * VIDEO.fps) : 30,
    })}
  />
);

registerRoot(Racine);
