// Vector artwork is rasterized at the actual display scale when building a page.
enum {
    FILES,
    WEB,
    TERM,
    SETTINGS,
    EDIT,
    PHOTOS,
    CALC,
    STORE,
    APPS,
    TASKS,
    BRAND,
    SUN,
    FILTER
};

static const char *marks[] = {
    // FILES
    "<path d='M15 26V20H34L40 26H65V59H15Z' fill='#80caff'/>"
    "<rect x='14' y='29' width='52' height='32' rx='5' fill='url(#w)'/>",

    // WEB
    "<circle cx='40' cy='40' r='25'/>"
    "<ellipse cx='40' cy='40' rx='11' ry='25'/>"
    "<path d='M15 40H65M20 26Q40 32 60 26M20 54Q40 48 60 54'/>",

    // TERM
    "<rect x='12' y='18' width='56' height='44' rx='7' fill='#111d34' stroke='#8090ac' stroke-width='1'/>"
    "<path d='M23 31L34 40 23 49M40 49H55' stroke-width='5'/>",

    // SETTINGS
    "<g transform='translate(40 40)'>"
    "<circle r='16' stroke-width='9'/>"
    "<path d='M0 -24V-18M0 24V18M-24 0H-18M24 0H18M-17 -17L-13 -13M17 17L13 13M17 -17L13 -13M-17 17L-13 13' stroke-width='8'/>"
    "</g>",

    // EDIT
    "<g transform='rotate(43 40 40)' stroke='none'>"
    "<rect x='32' y='13' width='16' height='46' rx='3' fill='url(#w)'/>"
    "<path d='M32 60L40 72 48 60Z' fill='#ffe2b0'/>"
    "<path d='M32 22H48' stroke='#e67b59'/>"
    "</g>",

    // PHOTOS
    "<circle cx='52' cy='24' r='7' stroke='none' fill='#ffec95'/>"
    "<path d='M11 59L30 29 42 45 50 36 68 59Z' fill='url(#w)' stroke='none'/>",

    // CALC
    "<rect x='19' y='12' width='42' height='56' rx='7' fill='url(#w)' stroke='none'/>"
    "<path stroke='#077b65' d='M28 23H52M28 39H36M32 35V43M45 39H53M29 52L35 58M35 52L29 58M45 53H53M45 58H53'/>",

    // STORE
    "<path d='M19 31H61L64 62H16Z' fill='url(#w)'/>"
    "<path d='M30 33V24A10 10 0 0 1 50 24V33'/>",

    // APPS
    "<g fill='#0c3141' stroke='none'>"
    "<rect x='15' y='15' width='21' height='21' rx='5'/>"
    "<rect x='44' y='15' width='21' height='21' rx='5'/>"
    "<rect x='15' y='44' width='21' height='21' rx='5'/>"
    "<rect x='44' y='44' width='21' height='21' rx='5'/>"
    "</g>",

    // TASKS
    "<rect x='12' y='26' width='43' height='36' rx='6'/>"
    "<path d='M25 26V14H68V50H55'/>",

    // BRAND
    "<path fill='#83efcf' stroke='none' d='M4 4H17Q38 4 38 38H25Q4 38 4 4M76 4H63Q42 4 42 38H55Q76 38 76 4M4 76H17Q38 76 38 42H25Q4 42 4 76M76 76H63Q42 76 42 42H55Q76 42 76 76'/>",

    // SUN
    "<g stroke='#ffcd58'>"
    "<circle cx='48' cy='32' r='14'/>"
    "<path d='M48 6V11M68 12L64 17M69 32H75M28 12L32 17'/>"
    "</g>"
    "<path fill='#152e53' d='M20 64A12 12 0 0 1 21 40A17 17 0 0 1 54 44A10 10 0 0 1 54 64Z'/>",

    // FILTER
    "<path d='M10 25H70M10 55H70'/>"
    "<g fill='#1d3351'>"
    "<circle cx='31' cy='25' r='8'/>"
    "<circle cx='50' cy='55' r='8'/>"
    "</g>"
};

static GtkWidget *art(int id, int size, gboolean tile) {
    const char *colors[][2] = {
        {"59ceff", "064cca"},
        {"4cead9", "007f9c"},
        {"687da6", "0e192e"},
        {"b49cff", "6130dd"},
        {"ffda63", "ea5223"},
        {"ffb474", "ed346a"},
        {"7ef9bc", "009073"},
        {"c19aff", "5335e3"}
    };

    const char *shape = marks[id];
    if (!tile && id == FILES) {
        shape = "<path d='M11 62V17H31L39 25H69V62Z'/>";
    }
    if (!tile && id == TERM) {
        shape = "<rect x='10' y='16' width='60' height='48' rx='6'/><path d='M24 31L34 40 24 49M40 49H54'/>";
    }

    gchar *svg = g_strdup_printf(
        "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 80 80'>"
        "<defs>"
        "<linearGradient id='b' x2='40%%' y2='100%%'>"
        "<stop stop-color='#%s'/>"
        "<stop offset='1' stop-color='#%s'/>"
        "</linearGradient>"
        "<linearGradient id='w' x2='0' y2='1'>"
        "<stop stop-color='white'/>"
        "<stop offset='1' stop-color='#fff' stop-opacity='.7'/>"
        "</linearGradient>"
        "</defs>"
        "%s"
        "<g fill='none' stroke='white' stroke-width='%d' stroke-linecap='round' stroke-linejoin='round'>%s</g>"
        "</svg>",
        colors[id % 8][0],
        colors[id % 8][1],
        tile ? "<rect x='1' y='1' width='78' height='78' rx='21' fill='url(#b)' stroke='white' stroke-opacity='.32'/>" : "",
        tile ? 3 : 5,
        shape
    );

    int scale = gtk_widget_get_scale_factor(home);
    GInputStream *stream = g_memory_input_stream_new_from_data(svg, -1, g_free);
    GdkPixbuf *pixels = gdk_pixbuf_new_from_stream_at_scale(
        stream,
        size * scale,
        size * scale,
        TRUE,
        NULL,
        NULL
    );
    g_object_unref(stream);

    if (!pixels) {
        return gtk_image_new_from_icon_name("application-x-executable", GTK_ICON_SIZE_DIALOG);
    }

    cairo_surface_t *surf = gdk_cairo_surface_create_from_pixbuf(pixels, scale, NULL);
    GtkWidget *result = gtk_image_new_from_surface(surf);
    cairo_surface_destroy(surf);
    g_object_unref(pixels);

    return result;
}
