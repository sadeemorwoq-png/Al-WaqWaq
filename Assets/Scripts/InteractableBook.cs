using UnityEngine;
using UnityEngine.Events;

[RequireComponent(typeof(Collider2D))]
public class InteractableBook : MonoBehaviour
{
    [Header("UI Settings")]
    [Tooltip("The GameObject that contains the 'E to use' text. It will be shown/hidden automatically.")]
    [SerializeField] private GameObject interactUI;

    [Header("Cutscene Event")]
    [Tooltip("What happens when the book is collected? You can hook up your video player or cutscene logic here later.")]
    public UnityEvent onBookCollected;

    private bool isPlayerInRange = false;

    private void Start()
    {
        // Make sure the "E to use" text is hidden when the game starts
        if (interactUI != null)
        {
            interactUI.SetActive(false);
        }
    }

    private void Update()
    {
        // Check if the player is near the book and presses the 'E' key
        if (isPlayerInRange && Input.GetKeyDown(KeyCode.E))
        {
            CollectBook();
        }
    }

    private void CollectBook()
    {
        Debug.Log("Book collected! Triggering cutscene...");

        // Hide the interaction text
        if (interactUI != null)
        {
            interactUI.SetActive(false);
        }

        // Trigger the cutscene event (you can set this up in the Inspector later)
        onBookCollected?.Invoke();

        // Disable the book so it disappears and can't be collected again
        gameObject.SetActive(false);
        
        // Alternatively, you can use Destroy(gameObject) if you want to completely remove it
    }

    // Triggered when something enters the book's collider
    private void OnTriggerEnter2D(Collider2D collision)
    {
        // Check if the object that entered has the "Player" tag
        if (collision.CompareTag("Player"))
        {
            isPlayerInRange = true;
            
            // Show the "E to use" text
            if (interactUI != null)
            {
                interactUI.SetActive(true);
            }
        }
    }

    // Triggered when something leaves the book's collider
    private void OnTriggerExit2D(Collider2D collision)
    {
        // Check if the player walked away
        if (collision.CompareTag("Player"))
        {
            isPlayerInRange = false;
            
            // Hide the "E to use" text
            if (interactUI != null)
            {
                interactUI.SetActive(false);
            }
        }
    }
}
