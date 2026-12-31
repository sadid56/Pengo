#include "art.h"

static GtkWidget *device_status, *date_text, *weather, *brand, *panel, *header, *clock_box, *weather_icon;
static GdkPixbuf *wallpaper;
static cairo_surface_t *backdrop;
static int cached_width, cached_height;
static int dock_height, icon_size;
static gchar *city, *prefs;
static guint weather_generation;
static gboolean drawer;

static void theme(void) {
    const char *css =
        "#home, #bar { background: transparent; color: white; font-family: Sans; font-size: 14px; }"
        "#home label { color: white; text-shadow: 0 1px 3px rgba(0, 9, 35, .9); font-weight: 600; }"
        "#home #status { font-size: 14px; font-weight: 500; }"
        "#home #clock { font-size: 54px; font-weight: bold; letter-spacing: -2px; }"
        "#home #date { font-size: 16px; font-weight: 500; }"
        "#home #weather { font-size: 22px; }"
        "#home button, #bar button { background: none; box-shadow: none; border: none; padding: 2px; min-width: 0; min-height: 0; border-radius: 16px; }"
        "#home button:hover, #bar button:hover { background: rgba(126, 195, 236, .19); }"
        "#home button:active, #bar button:active { background: rgba(129, 230, 217, .36); }"
        "#home #find, #panel { background: rgba(14, 36, 67, .81); border: 1px solid rgba(185, 220, 248, .43); border-radius: 25px; }"
        "#home #find { background: rgba(87, 130, 183, .23); }"
        "#home entry { background: none; box-shadow: none; border: none; color: white; caret-color: white; padding: 2px 12px; min-height: 40px; font-size: 16px; }"
        "#home entry placeholder { color: #d8e5f5; }"
        "#home entry image { color: white; }"
        "#home #find button { padding: 0 12px; }"
        "#home #find separator { margin: 10px 0; background: rgba(223, 241, 255, .36); }"
        "#home flowboxchild { padding: 0; }"
        "#home scrolledwindow, #home viewport, #home flowbox { background: transparent; }"
        "#home #grid label { font-size: 13px; }"
        "#panel { padding: 6px 10px; background: rgba(9, 30, 51, .89); border-color: rgba(190, 237, 244, .3); }"
        "#bar #apps { background: #87f2d6; }"
        "#bar #panel.light, #home.light #find { background: rgba(219, 246, 255, .32); }"
        "#home.compact #clock { font-size: 27px; letter-spacing: 0; }"
        "#home.compact #date { font-size: 13px; }"
        "#home.compact #weather { font-size: 16px; }";

    gtk_css_provider_load_from_data(style, css, -1, NULL);
    gtk_style_context_add_provider_for_screen(
        gdk_screen_get_default(),
        GTK_STYLE_PROVIDER(style),
        GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
    );
}

// The dock and desktop share one cached cover image, including without a compositor.
static gboolean paint(GtkWidget *w, cairo_t *cr, gpointer unused) {
    int scale = gtk_widget_get_scale_factor(w);
    int width = gdk_screen_get_width(gtk_widget_get_screen(w)) * scale;
    int height = gdk_screen_get_height(gtk_widget_get_screen(w)) * scale;

    if (wallpaper && (cached_width != width || cached_height != height)) {
        if (backdrop) cairo_surface_destroy(backdrop);
        cached_width = width;
        cached_height = height;
        GdkPixbuf *scaled = gdk_pixbuf_new(GDK_COLORSPACE_RGB, FALSE, 8, width, height);
        int iw = gdk_pixbuf_get_width(wallpaper);
        int ih = gdk_pixbuf_get_height(wallpaper);
        double zoom = MAX(width / (double)iw, height / (double)ih);

        gdk_pixbuf_scale(
            wallpaper,
            scaled,
            0, 0,
            width, height,
            (width - iw * zoom) / 2,
            (height - ih * zoom) * .56,
            zoom, zoom,
            GDK_INTERP_BILINEAR
        );
        backdrop = gdk_cairo_surface_create_from_pixbuf(scaled, 1, NULL);
        g_object_unref(scaled);
    }

    cairo_save(cr);
    if (w == dock) {
        cairo_translate(cr, 0, dock_height - height / (double)scale);
    }
    cairo_scale(cr, 1.0 / scale, 1.0 / scale);

    if (backdrop) {
        cairo_set_source_surface(cr, backdrop, 0, 0);
    } else {
        cairo_set_source_rgb(cr, .05, .13, .24);
    }

    cairo_paint(cr);
    cairo_set_source_rgba(cr, .01, .07, .16, light ? .03 : (drawer || tasks ? .62 : .16));
    cairo_paint(cr);
    cairo_restore(cr);

    return FALSE;
}

static gboolean tick(gpointer unused) {
    gchar *info = NULL;

    if (g_file_get_contents("/tmp/lm-lite-status", &info, NULL, NULL) &&
        strlen(info) < 40 &&
        g_utf8_validate(info, -1, NULL)) {
        gtk_label_set_text(GTK_LABEL(device_status), info);
    }
    g_free(info);

    GDateTime *now = g_date_time_new_now_local();
    gchar *t = g_date_time_format(now, "%H:%M");
    gchar *d = g_date_time_format(now, "%A, %e %B");

    gtk_label_set_text(GTK_LABEL(clock_text), t);
    gtk_label_set_text(GTK_LABEL(date_text), d);

    g_free(t);
    g_free(d);
    g_date_time_unref(now);

    return G_SOURCE_CONTINUE;
}

static void received(GObject *obj, GAsyncResult *result, gpointer data) {
    gchar *text = NULL;
    gboolean ok = g_subprocess_communicate_utf8_finish(G_SUBPROCESS(obj), result, &text, NULL, NULL);

    if (GPOINTER_TO_UINT(data) == weather_generation) {
        char *end = NULL;
        long degrees = ok && text ? strtol(text, &end, 10) : 0;

        if (end && end != text && degrees >= -100 && degrees <= 80 &&
            g_subprocess_get_successful(G_SUBPROCESS(obj))) {
            gchar *temp = g_strdup_printf("%ld°", degrees);
            gtk_label_set_text(GTK_LABEL(weather), temp);
            g_free(temp);
        } else {
            gtk_label_set_text(GTK_LABEL(weather), "—");
        }
    }

    g_free(text);
}

static gboolean update_weather(gpointer unused) {
    weather_generation++;

    if (!city || !*city) {
        gtk_label_set_text(GTK_LABEL(weather), "+");
        gtk_widget_set_tooltip_text(weather_icon, "Set weather city");
        return G_SOURCE_CONTINUE;
    }

    // Skip spawning curl when the Android status flag reports offline.
    gchar *net = NULL;
    if (g_file_get_contents("/tmp/lm-lite-status", &net, NULL, NULL) &&
        g_str_has_prefix(net, "Offline")) {
        g_free(net);
        gtk_label_set_text(GTK_LABEL(weather), "—");
        return G_SOURCE_CONTINUE;
    }
    g_free(net);

    gtk_widget_set_tooltip_text(weather_icon, city);

    gchar *place = g_uri_escape_string(city, NULL, FALSE);
    gchar *url = g_strdup_printf("https://wttr.in/%s?format=%%t&m", place);
    GSubprocess *p = g_subprocess_new(
        G_SUBPROCESS_FLAGS_STDOUT_PIPE | G_SUBPROCESS_FLAGS_STDERR_SILENCE,
        NULL,
        "curl", "-q", "-fsS", "--max-time", "8", "--max-filesize", "128", url,
        NULL
    );

    gtk_label_set_text(GTK_LABEL(weather), p ? "…" : "—");

    if (p) {
        g_subprocess_communicate_utf8_async(p, NULL, NULL, received, GUINT_TO_POINTER(weather_generation));
        g_object_unref(p);
    }

    g_free(url);
    g_free(place);

    return G_SOURCE_CONTINUE;
}

static void apply_light(void) {
    GtkWidget *targets[] = {home, panel};

    for (int i = 0; i < 2; i++) {
        GtkStyleContext *ctx = gtk_widget_get_style_context(targets[i]);
        if (light) {
            gtk_style_context_add_class(ctx, "light");
        } else {
            gtk_style_context_remove_class(ctx, "light");
        }
    }

    gtk_widget_queue_draw(home);
    gtk_widget_queue_draw(dock);
}

static void launch_tool_from_dialog(GtkButton *button, gpointer cmd) {
    g_spawn_command_line_async((const char *)cmd, NULL);
    GtkWidget *dialog = gtk_widget_get_toplevel(GTK_WIDGET(button));
    if (GTK_IS_DIALOG(dialog)) {
        gtk_dialog_response(GTK_DIALOG(dialog), GTK_RESPONSE_CLOSE);
    }
}

static gboolean add_tool_button(GtkWidget *box, const char *label, const char *exe) {
    gchar *path = g_find_program_in_path(exe);
    if (!path) return FALSE;
    g_free(path);
    GtkWidget *btn = gtk_button_new_with_label(label);
    g_signal_connect(btn, "clicked", G_CALLBACK(launch_tool_from_dialog), (gpointer)exe);
    gtk_container_add(GTK_CONTAINER(box), btn);
    return TRUE;
}

static void settings(GtkButton *button, gpointer unused) {
    GtkWidget *dialog = gtk_dialog_new_with_buttons(
        "Pengo Lite Settings",
        GTK_WINDOW(home),
        GTK_DIALOG_MODAL | GTK_DIALOG_DESTROY_WITH_PARENT,
        "Cancel", GTK_RESPONSE_CANCEL,
        "Save", GTK_RESPONSE_OK,
        NULL
    );

    GtkWidget *box = gtk_dialog_get_content_area(GTK_DIALOG(dialog));
    gtk_box_set_spacing(GTK_BOX(box), 10);
    gtk_container_set_border_width(GTK_CONTAINER(box), 16);

    GtkWidget *entry = gtk_entry_new();
    GtkWidget *toggle = gtk_check_button_new_with_label("Light glass");
    gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(toggle), light);
    gtk_entry_set_max_length(GTK_ENTRY(entry), 64);
    gtk_entry_set_placeholder_text(GTK_ENTRY(entry), "Weather city (optional)");
    gtk_entry_set_text(GTK_ENTRY(entry), city ? city : "");

    gtk_container_add(GTK_CONTAINER(box), toggle);
    gtk_container_add(GTK_CONTAINER(box), entry);

    GtkWidget *note = gtk_label_new("Weather uses wttr.in (°C). Clear city to disable.");
    gtk_container_add(GTK_CONTAINER(box), note);

    GtkWidget *tools_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 6);
    gboolean has_tools = FALSE;
    has_tools |= add_tool_button(tools_box, "Appearance & Icons (LXAppearance)", "lxappearance");
    has_tools |= add_tool_button(tools_box, "Display & Resolution (ARandR)", "arandr");
    has_tools |= add_tool_button(tools_box, "Audio & Volume (PulseAudio)", "pavucontrol");
    if (has_tools) {
        gtk_container_add(GTK_CONTAINER(box), gtk_separator_new(GTK_ORIENTATION_HORIZONTAL));
        GtkWidget *sys_label = gtk_label_new("Desktop tools");
        gtk_label_set_xalign(GTK_LABEL(sys_label), 0);
        gtk_container_add(GTK_CONTAINER(box), sys_label);
        gtk_container_add(GTK_CONTAINER(box), tools_box);
    } else {
        gtk_widget_destroy(tools_box);
    }

    gtk_widget_show_all(dialog);

    if (gtk_dialog_run(GTK_DIALOG(dialog)) == GTK_RESPONSE_OK) {
        light = gtk_toggle_button_get_active(GTK_TOGGLE_BUTTON(toggle));
        g_free(city);
        city = g_strstrip(g_strdup(gtk_entry_get_text(GTK_ENTRY(entry))));

        gchar *data = g_strdup_printf("%d%s", light, city);
        g_mkdir_with_parents(g_get_user_config_dir(), 0700);
        g_file_set_contents(prefs, data, -1, NULL);
        g_free(data);

        apply_light();
        update_weather(NULL);
    }

    gtk_widget_destroy(dialog);
}
