--------------------------------------------------------------------------------
{-# LANGUAGE OverloadedStrings #-}

import Data.Char (toLower)
import Data.List (isSuffixOf)
import Data.Monoid (mappend)
import qualified Data.Text as T
import Hakyll
import Text.Pandoc.Definition

--------------------------------------------------------------------------------
main :: IO ()
main = hakyllWith config $ do
    match "images/*" $ do
        route idRoute
        compile copyFileCompiler

    match "CNAME" $ do
        route idRoute
        compile copyFileCompiler

    match "css/*" $ do
        route idRoute
        compile compressCssCompiler

    match "fonts/*" $ do
        route idRoute
        compile copyFileCompiler

    match
        ( fromList
            [ "Contact.lagda.md"
            , "Links.lagda.md"
            , "Projects.lagda.md"
            ]
        )
        $ do
            route $
                customRoute
                    (map toLower . toFilePath)
                    `composeRoutes` lagdaRoute
            compile $
                lagdaCompiler
                    >>= loadAndApplyTemplate "templates/default.html" lagdaCtx
                    >>= relativizeUrls

    match "Home.lagda.md" $ do
        route $ constRoute "index.html"
        compile $ do
            posts <- recentFirst =<< loadAll "posts/*"
            let indexCtx =
                    listField "posts" postCtx (return posts)
                        `mappend` lagdaCtx

            getResourceBody
                >>= applyAsTemplate indexCtx
                >>= renderLagda
                >>= loadAndApplyTemplate "templates/default.html" indexCtx
                >>= relativizeUrls

    match "posts/*" $ do
        route lagdaRoute
        compile $ do
            isLagda <-
                (".lagda.md" `isSuffixOf`) . toFilePath <$> getUnderlying
            let ctx =
                    if isLagda
                        then
                            constField
                                "hideTitle"
                                "true"
                                `mappend` postCtx
                        else postCtx
                compiler = if isLagda then lagdaCompiler else pandocCompiler
            compiler
                >>= loadAndApplyTemplate "templates/post.html" ctx
                >>= loadAndApplyTemplate "templates/default.html" ctx
                >>= relativizeUrls

    match "Blog.lagda.md" $ do
        route $ constRoute "blog.html"
        compile $ do
            posts <- recentFirst =<< loadAll "posts/*"
            let blogCtx =
                    listField "posts" postCtx (return posts)
                        `mappend` lagdaCtx

            getResourceBody
                >>= applyAsTemplate blogCtx
                >>= renderLagda
                >>= loadAndApplyTemplate "templates/default.html" blogCtx
                >>= relativizeUrls

    match "templates/*" $ compile templateBodyCompiler

config :: Configuration
config = defaultConfiguration{destinationDirectory = "docs"}

--------------------------------------------------------------------------------
postCtx :: Context String
postCtx =
    dateField "date" "%B %e, %Y"
        `mappend` defaultContext

lagdaCtx :: Context String
lagdaCtx = constField "hideTitle" "true" `mappend` defaultContext

lagdaRoute :: Routes
lagdaRoute =
    gsubRoute
        "\\.lagda\\.md$"
        (const ".html")
        `composeRoutes` setExtension "html"

renderLagda :: Item String -> Compiler (Item String)
renderLagda =
    renderPandocWithTransform
        defaultHakyllReaderOptions
        defaultHakyllWriterOptions
        promoteModule

lagdaCompiler :: Compiler (Item String)
lagdaCompiler =
    pandocCompilerWithTransform
        defaultHakyllReaderOptions
        defaultHakyllWriterOptions
        promoteModule

promoteModule :: Pandoc -> Pandoc
promoteModule (Pandoc meta blocks) = Pandoc meta (go blocks)
  where
    go (CodeBlock a@(_, cs, _) code : bs)
        | "agda" `elem` cs
        , (l : ls) <- dropWhile (T.null . T.strip) (T.lines code)
        , "module " `T.isPrefixOf` T.stripStart l =
            let rest = T.unlines $ dropWhile (T.null . T.strip) ls
             in Header
                    1
                    ("", ["module-title"], [])
                    [Code ("", ["agda"], []) (T.strip l)]
                    : [CodeBlock a rest | not (T.null rest)]
                    ++ bs
    go (b : bs) = b : go bs
    go [] = []
