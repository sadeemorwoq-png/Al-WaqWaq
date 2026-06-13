using System.Collections;
using UnityEngine;
using UnityEngine.Video;
using UnityEngine.UI;

[RequireComponent(typeof(VideoPlayer))]
public class VideoFader : MonoBehaviour
{
    [Header("Fade Settings")]
    [Tooltip("How long it takes to fade to black.")]
    public float fadeDuration = 1f;

    private VideoPlayer videoPlayer;
    private Image blackScreen;

    private void Awake()
    {
        videoPlayer = GetComponent<VideoPlayer>();
        
        // Hide the video completely at start
        videoPlayer.targetCameraAlpha = 0f;
        
        // Listen for when the video reaches the end
        videoPlayer.loopPointReached += OnVideoEnded;

        // Automatically create the black screen UI so you don't have to!
        CreateBlackScreen();
    }

    private void CreateBlackScreen()
    {
        // Create a Canvas that draws over EVERYTHING on the screen
        GameObject canvasObj = new GameObject("CinematicBlackScreen");
        Canvas canvas = canvasObj.AddComponent<Canvas>();
        canvas.renderMode = RenderMode.ScreenSpaceOverlay;
        canvas.sortingOrder = 32000; // Extremely high order to cover UI/Game

        // Create the black image
        GameObject imageObj = new GameObject("BlackImage");
        imageObj.transform.SetParent(canvasObj.transform, false);
        blackScreen = imageObj.AddComponent<Image>();
        blackScreen.color = new Color(0, 0, 0, 0); // Start completely transparent

        // Stretch the image to cover the whole screen perfectly
        RectTransform rt = blackScreen.GetComponent<RectTransform>();
        rt.anchorMin = Vector2.zero;
        rt.anchorMax = Vector2.one;
        rt.sizeDelta = Vector2.zero;
    }

    // Call this from your Book's Unity Event!
    public void PlayWithFade()
    {
        StartCoroutine(StartCutsceneSequence());
    }

    private IEnumerator StartCutsceneSequence()
    {
        // 1. Fade the entire game to solid black
        yield return FadeScreen(0f, 1f);

        // 2. Prepare the video in the background while the screen is black
        videoPlayer.Prepare();
        while (!videoPlayer.isPrepared)
        {
            yield return null;
        }

        // 3. Set the video to fully solid (it's hidden behind the black screen right now)
        videoPlayer.targetCameraAlpha = 1f;
        if (videoPlayer.audioOutputMode == VideoAudioOutputMode.Direct)
        {
            videoPlayer.SetDirectAudioVolume(0, 1f);
        }

        // 4. Start playing the video
        videoPlayer.Play();

        // Wait a tiny fraction of a second just to ensure the video's first frame is painted
        yield return new WaitForSeconds(0.1f);

        // 5. Fade the black screen away, revealing the perfectly playing video!
        yield return FadeScreen(1f, 0f);
    }

    private void OnVideoEnded(VideoPlayer vp)
    {
        // When the video is done, trigger the end sequence
        StartCoroutine(EndCutsceneSequence());
    }

    private IEnumerator EndCutsceneSequence()
    {
        // 1. Fade from the video back to solid black
        yield return FadeScreen(0f, 1f);

        // 2. Stop and hide the video player
        videoPlayer.Stop();
        videoPlayer.targetCameraAlpha = 0f;

        // 3. Fade the black screen away to reveal the game again!
        yield return FadeScreen(1f, 0f);
    }

    private IEnumerator FadeScreen(float startAlpha, float endAlpha)
    {
        float timer = 0f;
        Color c = blackScreen.color;

        while (timer < fadeDuration)
        {
            timer += Time.deltaTime;
            float progress = timer / fadeDuration;
            
            c.a = Mathf.Lerp(startAlpha, endAlpha, progress);
            blackScreen.color = c;

            yield return null;
        }

        c.a = endAlpha;
        blackScreen.color = c;
    }
}
