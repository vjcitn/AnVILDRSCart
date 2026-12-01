test_that("mod_cart add_item dedupes by id and remove_selected removes rows", {
    shiny::testServer(mod_cart_server, {
        expect_equal(nrow(cart()), 0)

        add_item(id = "a", name = "A", size = 10, backend = "starterkit")
        expect_equal(nrow(cart()), 1)

        # duplicate id is a no-op
        add_item(id = "a", name = "A", size = 10, backend = "starterkit")
        expect_equal(nrow(cart()), 1)

        add_item(id = "b", name = "B", size = 20, backend = "anvil", uri = "drs://x/b")
        expect_equal(nrow(cart()), 2)
        expect_equal(cart()$id, c("a", "b"))

        session$setInputs(cart_table_rows_selected = 1, remove_selected = 1)
        expect_equal(nrow(cart()), 1)
        expect_equal(cart()$id, "b")
    })
})

test_that("mod_cart clear() empties the cart and summary reflects totals", {
    shiny::testServer(mod_cart_server, {
        add_item(id = "a", name = "A", size = 10, backend = "starterkit")
        add_item(id = "b", name = "B", size = 20, backend = "starterkit")
        expect_match(output$summary, "2 item")

        clear()
        session$flushReact()
        expect_equal(nrow(cart()), 0)
        expect_match(output$summary, "0 item")
    })
})
