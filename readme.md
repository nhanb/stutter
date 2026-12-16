# stutter

is an HTML generator library in Zig using a LISP-like DSL. Here's a sample:

```
(doctype)
(html
  [:lang 'en']
  (head
    (meta [:charset "utf-8"])
    (title "Home"))
  (body
    (h1 [:class "foo" :id "bar"] "This is my home.")
    (input [:disabled true :required false])
    (p [:escaped "&<>'\"\\"] "&<>'\"\\")
    "free text"
    "more free text"))
```

It's a work in progress that still lacks basic features:

- variables
- conditionals
- loops
- fragments/imports

## Usage

To use it as a library, see the tests in **src/htmlgen.zig**.

There's also the main executable that reads the DSL from stdin and writes HTML to stdout. For example:

```sh
$ cat src/htmlgen_test_input.txt | zig build run
# <!DOCTYPE html>
# <html lang="en">
#   <head>
#     <meta charset="utf-8">
#     <title>
#       Home
#     </title>
#   </head>
#   <body>
#     <h1 class="foo" id="bar">
#       This is my home.
#     </h1>
#     <input disabled>
#     <p escaped="&amp;&lt;&gt;&#39;&quot;\">
#       &amp;&lt;&gt;&#39;&quot;\
#     </p>
#     free text
#     more free text
#   </body>
# </html>
```
