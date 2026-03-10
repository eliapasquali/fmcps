#let notes(
  author: "Name Surname",
  id: "123456",
  title: "Title",
  subtitle: "Subtitle",
  lang: "en",
  body,
) = {
  set document(author: author, title: title)

  set heading(numbering: "1.")

  align(
    center,
    [
      #align(
        center,
        [#image("../assets/images/unipd.svg", width: 50%)],
      )
      #v(1fr)
      #text(weight: "bold", size: 22pt, [ #title ])
      #v(1em)
      #text(weight: "semibold", size: 18pt, [ #subtitle ])
      #v(1em)
      #text(size: 14pt, [ #author #id])


      #v(1fr)
      #line(length: 100%)
      #smallcaps([ Unipd 2024-2025 ])
    ],
  )

  pagebreak()

  outline(indent: auto, depth: 5)

  pagebreak()

  body
}
