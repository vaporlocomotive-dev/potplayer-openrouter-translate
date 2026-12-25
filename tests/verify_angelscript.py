#!/usr/bin/env python3
"""
Evidence-first TDD verification suite for SubtitleTranslate - OpenRouter.as.

Part A: Static, encoding, lexer, PotPlayer API/arity, and invariant checks
        directly against the real repository files on disk.
Part B: Source-faithful AngelScript-subset interpreter executing the real
        functions from SubtitleTranslate - OpenRouter.as against all PR #1-#3
        regression cases and all Round 4 findings (A1-A4, B1-B4, C1-C6).
"""

from __future__ import annotations

import json
import math
import os
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Sequence, Tuple

REPO_DIR = Path(__file__).resolve().parent.parent
AS_FILE = REPO_DIR / "SubtitleTranslate - OpenRouter.as"
API_TXT = Path(os.environ.get("POTPLAYER_API_TXT", r"C:\Program Files\DAUM\PotPlayer\Extension\api.txt"))


# ============================================================================
# Result tracking
# ============================================================================

@dataclass
class CheckResult:
    group: str
    name: str
    passed: bool
    detail: str = ""


class Suite:
    def __init__(self) -> None:
        self.results: List[CheckResult] = []

    def record(self, group: str, name: str, passed: bool, detail: str = "") -> None:
        self.results.append(CheckResult(group, name, bool(passed), detail))

    def check(self, group: str, name: str, cond: bool, detail: str = "") -> None:
        self.record(group, name, cond, "" if cond else detail)

    def eq(self, group: str, name: str, actual: Any, expected: Any) -> None:
        if actual == expected:
            self.record(group, name, True)
        else:
            self.record(
                group,
                name,
                False,
                f"expected={expected!r}, actual={actual!r}",
            )


# ============================================================================
# Lexer for AngelScript subset (with string escape & syntax checks)
# ============================================================================

@dataclass
class Token:
    kind: str  # IDENT, STRING, INT, FLOAT, OP, PUNCT, CHAR, EOF
    value: Any
    line: int
    col: int
    raw: str = ""


KEYWORDS = {
    "void", "bool", "int", "uint", "int8", "uint8", "int16", "uint16",
    "int32", "uint32", "int64", "uint64", "float", "double", "intptr",
    "uintptr", "string", "array", "JsonValue", "JsonReader",
    "const", "in", "out", "inout",
    "if", "else", "while", "for", "return", "break", "continue",
    "true", "false", "null",
}

TYPE_STARTERS = {
    "void", "bool", "int", "uint", "int8", "uint8", "int16", "uint16",
    "int32", "uint32", "int64", "uint64", "float", "double", "intptr",
    "uintptr", "string", "array", "JsonValue", "JsonReader", "const",
}

MULTI_OPS = (
    "&&", "||", "==", "!=", "<=", ">=", "++", "--", "+=", "-=", "*=", "/=", "%=",
)
SINGLE_OPS = set("+-*/%=<>!&|?:")
PUNCTS = set("(){}[];,.")


class LexError(Exception):
    pass


def lex_angelscript(source: str) -> Tuple[List[Token], List[str], List[Token]]:
    """
    Tokenizes AngelScript source.
    Returns (tokens, lex_errors, char_literal_tokens).
    String tokens store decoded UTF-8/raw bytes as `value`.
    """
    tokens: List[Token] = []
    errors: List[str] = []
    char_lits: List[Token] = []

    n = len(source)
    i = 0
    line = 1
    col = 1

    def advance(count: int = 1) -> None:
        nonlocal i, line, col
        for _ in range(count):
            if i < n:
                if source[i] == "\n":
                    line += 1
                    col = 1
                else:
                    col += 1
                i += 1

    while i < n:
        ch = source[i]

        # Whitespace
        if ch in " \t\r\n":
            advance()
            continue

        # Line comment
        if ch == "/" and i + 1 < n and source[i + 1] == "/":
            while i < n and source[i] != "\n":
                advance()
            continue

        # Block comment
        if ch == "/" and i + 1 < n and source[i + 1] == "*":
            start_line, start_col = line, col
            advance(2)
            closed = False
            while i + 1 < n:
                if source[i] == "*" and source[i + 1] == "/":
                    advance(2)
                    closed = True
                    break
                advance()
            if not closed:
                errors.append(f"L{start_line}:{start_col}: unclosed block comment")
                break
            continue

        # String literal
        if ch == '"':
            start_line, start_col = line, col
            start_i = i
            advance()
            buf = bytearray()
            closed = False
            while i < n:
                c = source[i]
                if c == '"':
                    advance()
                    closed = True
                    break
                if c == "\n" or c == "\r":
                    errors.append(f"L{start_line}:{start_col}: unescaped newline in string literal")
                    break
                if c == "\\":
                    advance()
                    if i >= n:
                        errors.append(f"L{start_line}:{start_col}: trailing backslash in string")
                        break
                    esc = source[i]
                    simple = {
                        "\\": b"\\",
                        '"': b'"',
                        "'": b"'",
                        "n": b"\n",
                        "r": b"\r",
                        "t": b"\t",
                        "0": b"\x00",
                        "a": b"\x07",
                        "b": b"\x08",
                        "f": b"\x0c",
                        "v": b"\x0b",
                    }
                    if esc in simple:
                        buf.extend(simple[esc])
                        advance()
                    elif esc == "x":
                        advance()
                        hex_digits = ""
                        while i < n and len(hex_digits) < 2 and source[i] in "0123456789abcdefABCDEF":
                            hex_digits += source[i]
                            advance()
                        if len(hex_digits) == 0:
                            errors.append(f"L{line}:{col}: invalid \\x escape in string")
                        else:
                            buf.append(int(hex_digits, 16))
                    elif esc == "u":
                        advance()
                        hex_digits = source[i:i + 4]
                        if len(hex_digits) == 4 and all(h in "0123456789abcdefABCDEF" for h in hex_digits):
                            buf.extend(chr(int(hex_digits, 16)).encode("utf-8"))
                            advance(4)
                        else:
                            errors.append(f"L{line}:{col}: invalid \\u escape in string")
                    else:
                        errors.append(f"L{line}:{col}: invalid string escape \\{esc}")
                        buf.extend(esc.encode("utf-8"))
                        advance()
                else:
                    buf.extend(c.encode("utf-8"))
                    advance()
            if not closed:
                errors.append(f"L{start_line}:{start_col}: unterminated string literal")
            tokens.append(Token("STRING", bytes(buf), start_line, start_col, source[start_i:i]))
            continue

        # C-style single-quoted char literal (flagged in static checks)
        if ch == "'":
            start_line, start_col = line, col
            start_i = i
            advance()
            while i < n and source[i] != "'" and source[i] != "\n":
                if source[i] == "\\":
                    advance(2)
                else:
                    advance()
            if i < n and source[i] == "'":
                advance()
            tok = Token("CHAR", source[start_i:i], start_line, start_col, source[start_i:i])
            char_lits.append(tok)
            tokens.append(tok)
            continue

        # Numbers
        if ch.isdigit():
            start_line, start_col = line, col
            start_i = i
            is_float = False
            while i < n and source[i].isdigit():
                advance()
            if i < n and source[i] == "." and i + 1 < n and source[i + 1].isdigit():
                is_float = True
                advance()
                while i < n and source[i].isdigit():
                    advance()
            raw = source[start_i:i]
            val: Any = float(raw) if is_float else int(raw)
            tokens.append(Token("FLOAT" if is_float else "INT", val, start_line, start_col, raw))
            continue

        # Identifiers / keywords
        if ch.isalpha() or ch == "_":
            start_line, start_col = line, col
            start_i = i
            while i < n and (source[i].isalnum() or source[i] == "_"):
                advance()
            raw = source[start_i:i]
            tokens.append(Token("IDENT", raw, start_line, start_col, raw))
            continue

        # Multi-char operators
        matched_multi = False
        for op in MULTI_OPS:
            if source.startswith(op, i):
                tokens.append(Token("OP", op, line, col, op))
                advance(len(op))
                matched_multi = True
                break
        if matched_multi:
            continue

        # Single-char operators
        if ch in SINGLE_OPS:
            tokens.append(Token("OP", ch, line, col, ch))
            advance()
            continue

        # Punctuation
        if ch in PUNCTS:
            tokens.append(Token("PUNCT", ch, line, col, ch))
            advance()
            continue

        errors.append(f"L{line}:{col}: unexpected character {ch!r}")
        advance()

    tokens.append(Token("EOF", "", line, col, ""))
    return tokens, errors, char_lits


# ============================================================================
# AST Nodes & Recursive-Descent Parser
# ============================================================================

@dataclass
class ParamDecl:
    type_name: str
    ref_mode: Optional[str]  # None, "in", "out", "inout"
    is_const: bool
    name: str
    default_expr: Optional[Any]
    line: int


@dataclass
class GlobalVarDecl:
    type_name: str
    name: str
    init_expr: Optional[Any]
    line: int


@dataclass
class FuncDecl:
    return_type: str
    name: str
    params: List[ParamDecl]
    body: Any  # BlockStmt
    line: int


@dataclass
class BlockStmt:
    stmts: List[Any]
    line: int


@dataclass
class VarDeclItem:
    name: str
    init_expr: Optional[Any]


@dataclass
class VarDeclStmt:
    type_name: str
    items: List[VarDeclItem]
    line: int


@dataclass
class IfStmt:
    cond: Any
    then_branch: Any
    else_branch: Optional[Any]
    line: int


@dataclass
class WhileStmt:
    cond: Any
    body: Any
    line: int


@dataclass
class ForStmt:
    init: Optional[Any]
    cond: Optional[Any]
    update: Optional[Any]
    body: Any
    line: int


@dataclass
class ReturnStmt:
    expr: Optional[Any]
    line: int


@dataclass
class BreakStmt:
    line: int


@dataclass
class ContinueStmt:
    line: int


@dataclass
class ExprStmt:
    expr: Any
    line: int


@dataclass
class LiteralExpr:
    kind: str  # "string", "int", "float", "bool", "null"
    value: Any
    line: int


@dataclass
class ArrayInitExpr:
    elements: List[Any]
    line: int


@dataclass
class IdentExpr:
    name: str
    line: int


@dataclass
class UnaryExpr:
    op: str
    operand: Any
    line: int


@dataclass
class PostfixExpr:
    op: str
    operand: Any
    line: int


@dataclass
class BinaryExpr:
    op: str
    left: Any
    right: Any
    line: int


@dataclass
class TernaryExpr:
    cond: Any
    then_expr: Any
    else_expr: Any
    line: int


@dataclass
class AssignExpr:
    op: str
    target: Any
    value: Any
    line: int


@dataclass
class CallExpr:
    callee: str
    args: List[Any]
    line: int


@dataclass
class MethodCallExpr:
    receiver: Any
    method: str
    args: List[Any]
    line: int


@dataclass
class IndexExpr:
    target: Any
    index: Any
    line: int


@dataclass
class Program:
    globals: List[GlobalVarDecl]
    functions: List[FuncDecl]


class ParseError(Exception):
    pass


class Parser:
    def __init__(self, tokens: List[Token]) -> None:
        self.tokens = tokens
        self.pos = 0

    def peek(self, offset: int = 0) -> Token:
        idx = self.pos + offset
        if idx >= len(self.tokens):
            return self.tokens[-1]
        return self.tokens[idx]

    def match(self, kind: str, value: Optional[Any] = None) -> Optional[Token]:
        tok = self.peek()
        if tok.kind == kind and (value is None or tok.value == value):
            self.pos += 1
            return tok
        return None

    def expect(self, kind: str, value: Optional[Any] = None) -> Token:
        tok = self.peek()
        if tok.kind == kind and (value is None or tok.value == value):
            self.pos += 1
            return tok
        raise ParseError(
            f"L{tok.line}:{tok.col}: expected {kind} {value!r}, got {tok.kind} {tok.value!r}"
        )

    def parse_type(self) -> Tuple[str, bool]:
        is_const = False
        if self.match("IDENT", "const"):
            is_const = True
        tok = self.expect("IDENT")
        tname = tok.value
        if tname == "array":
            self.expect("OP", "<")
            inner, _ = self.parse_type()
            self.expect("OP", ">")
            tname = f"array<{inner}>"
        return tname, is_const

    def looks_like_var_decl(self) -> bool:
        tok = self.peek()
        if tok.kind != "IDENT" or tok.value not in TYPE_STARTERS:
            return False
        save = self.pos
        try:
            self.parse_type()
            nxt = self.peek()
            return nxt.kind == "IDENT" and nxt.value not in KEYWORDS
        except ParseError:
            return False
        finally:
            self.pos = save

    def parse_program(self) -> Program:
        globals_list: List[GlobalVarDecl] = []
        functions_list: List[FuncDecl] = []

        while self.peek().kind != "EOF":
            line = self.peek().line
            tname, _ = self.parse_type()
            name_tok = self.expect("IDENT")
            name = name_tok.value
            if self.match("PUNCT", "("):
                params = self.parse_params()
                self.expect("PUNCT", ")")
                body = self.parse_block()
                functions_list.append(FuncDecl(tname, name, params, body, line))
            else:
                init_expr = None
                if self.match("OP", "="):
                    if self.peek().kind == "PUNCT" and self.peek().value == "{":
                        init_expr = self.parse_array_init()
                    else:
                        init_expr = self.parse_expr()
                self.expect("PUNCT", ";")
                globals_list.append(GlobalVarDecl(tname, name, init_expr, line))

        return Program(globals_list, functions_list)

    def parse_array_init(self) -> ArrayInitExpr:
        tok = self.expect("PUNCT", "{")
        elems: List[Any] = []
        while not (self.peek().kind == "PUNCT" and self.peek().value == "}"):
            elems.append(self.parse_expr())
            if not self.match("PUNCT", ","):
                break
        self.expect("PUNCT", "}")
        return ArrayInitExpr(elems, tok.line)

    def parse_params(self) -> List[ParamDecl]:
        params: List[ParamDecl] = []
        if self.peek().kind == "PUNCT" and self.peek().value == ")":
            return params
        while True:
            line = self.peek().line
            tname, is_const = self.parse_type()
            ref_mode = None
            if self.match("OP", "&"):
                if self.peek().kind == "IDENT" and self.peek().value in ("in", "out", "inout"):
                    ref_mode = self.peek().value
                    self.pos += 1
                else:
                    ref_mode = "inout"
            pname = self.expect("IDENT").value
            default_expr = None
            if self.match("OP", "="):
                default_expr = self.parse_expr()
            params.append(ParamDecl(tname, ref_mode, is_const, pname, default_expr, line))
            if not self.match("PUNCT", ","):
                break
        return params

    def parse_block(self) -> BlockStmt:
        tok = self.expect("PUNCT", "{")
        stmts: List[Any] = []
        while not (self.peek().kind == "PUNCT" and self.peek().value == "}"):
            if self.peek().kind == "EOF":
                raise ParseError(f"L{tok.line}:{tok.col}: unclosed block")
            stmts.append(self.parse_stmt())
        self.expect("PUNCT", "}")
        return BlockStmt(stmts, tok.line)

    def parse_stmt(self) -> Any:
        tok = self.peek()
        if tok.kind == "PUNCT" and tok.value == "{":
            return self.parse_block()
        if tok.kind == "PUNCT" and tok.value == ";":
            self.pos += 1
            return BlockStmt([], tok.line)
        if tok.kind == "IDENT" and tok.value == "if":
            return self.parse_if()
        if tok.kind == "IDENT" and tok.value == "while":
            return self.parse_while()
        if tok.kind == "IDENT" and tok.value == "for":
            return self.parse_for()
        if tok.kind == "IDENT" and tok.value == "return":
            self.pos += 1
            expr = None
            if not (self.peek().kind == "PUNCT" and self.peek().value == ";"):
                expr = self.parse_expr()
            self.expect("PUNCT", ";")
            return ReturnStmt(expr, tok.line)
        if tok.kind == "IDENT" and tok.value == "break":
            self.pos += 1
            self.expect("PUNCT", ";")
            return BreakStmt(tok.line)
        if tok.kind == "IDENT" and tok.value == "continue":
            self.pos += 1
            self.expect("PUNCT", ";")
            return ContinueStmt(tok.line)
        if self.looks_like_var_decl():
            decl = self.parse_var_decl()
            self.expect("PUNCT", ";")
            return decl
        expr = self.parse_expr()
        self.expect("PUNCT", ";")
        return ExprStmt(expr, tok.line)

    def parse_var_decl(self) -> VarDeclStmt:
        line = self.peek().line
        tname, _ = self.parse_type()
        items: List[VarDeclItem] = []
        while True:
            vname = self.expect("IDENT").value
            init = None
            if self.match("OP", "="):
                if self.peek().kind == "PUNCT" and self.peek().value == "{":
                    init = self.parse_array_init()
                else:
                    init = self.parse_expr()
            items.append(VarDeclItem(vname, init))
            if not self.match("PUNCT", ","):
                break
        return VarDeclStmt(tname, items, line)

    def parse_if(self) -> IfStmt:
        tok = self.expect("IDENT", "if")
        self.expect("PUNCT", "(")
        cond = self.parse_expr()
        self.expect("PUNCT", ")")
        then_b = self.parse_stmt()
        else_b = None
        if self.match("IDENT", "else"):
            else_b = self.parse_stmt()
        return IfStmt(cond, then_b, else_b, tok.line)

    def parse_while(self) -> WhileStmt:
        tok = self.expect("IDENT", "while")
        self.expect("PUNCT", "(")
        cond = self.parse_expr()
        self.expect("PUNCT", ")")
        body = self.parse_stmt()
        return WhileStmt(cond, body, tok.line)

    def parse_for(self) -> ForStmt:
        tok = self.expect("IDENT", "for")
        self.expect("PUNCT", "(")
        init = None
        if not (self.peek().kind == "PUNCT" and self.peek().value == ";"):
            if self.looks_like_var_decl():
                init = self.parse_var_decl()
            else:
                init = self.parse_expr()
        self.expect("PUNCT", ";")
        cond = None
        if not (self.peek().kind == "PUNCT" and self.peek().value == ";"):
            cond = self.parse_expr()
        self.expect("PUNCT", ";")
        update = None
        if not (self.peek().kind == "PUNCT" and self.peek().value == ")"):
            update = self.parse_expr()
        self.expect("PUNCT", ")")
        body = self.parse_stmt()
        return ForStmt(init, cond, update, body, tok.line)

    def parse_expr(self) -> Any:
        return self.parse_assign()

    def parse_assign(self) -> Any:
        left = self.parse_ternary()
        tok = self.peek()
        if tok.kind == "OP" and tok.value in ("=", "+=", "-=", "*=", "/=", "%="):
            self.pos += 1
            right = self.parse_assign()
            return AssignExpr(tok.value, left, right, tok.line)
        return left

    def parse_ternary(self) -> Any:
        cond = self.parse_or()
        tok = self.peek()
        if self.match("OP", "?"):
            then_e = self.parse_expr()
            self.expect("OP", ":")
            else_e = self.parse_ternary()
            return TernaryExpr(cond, then_e, else_e, tok.line)
        return cond

    def parse_or(self) -> Any:
        left = self.parse_and()
        while self.peek().kind == "OP" and self.peek().value == "||":
            tok = self.peek()
            self.pos += 1
            left = BinaryExpr("||", left, self.parse_and(), tok.line)
        return left

    def parse_and(self) -> Any:
        left = self.parse_equality()
        while self.peek().kind == "OP" and self.peek().value == "&&":
            tok = self.peek()
            self.pos += 1
            left = BinaryExpr("&&", left, self.parse_equality(), tok.line)
        return left

    def parse_equality(self) -> Any:
        left = self.parse_relational()
        while self.peek().kind == "OP" and self.peek().value in ("==", "!="):
            tok = self.peek()
            self.pos += 1
            left = BinaryExpr(tok.value, left, self.parse_relational(), tok.line)
        return left

    def parse_relational(self) -> Any:
        left = self.parse_additive()
        while self.peek().kind == "OP" and self.peek().value in ("<", "<=", ">", ">="):
            tok = self.peek()
            self.pos += 1
            left = BinaryExpr(tok.value, left, self.parse_additive(), tok.line)
        return left

    def parse_additive(self) -> Any:
        left = self.parse_multiplicative()
        while self.peek().kind == "OP" and self.peek().value in ("+", "-"):
            tok = self.peek()
            self.pos += 1
            left = BinaryExpr(tok.value, left, self.parse_multiplicative(), tok.line)
        return left

    def parse_multiplicative(self) -> Any:
        left = self.parse_unary()
        while self.peek().kind == "OP" and self.peek().value in ("*", "/", "%"):
            tok = self.peek()
            self.pos += 1
            left = BinaryExpr(tok.value, left, self.parse_unary(), tok.line)
        return left

    def parse_unary(self) -> Any:
        tok = self.peek()
        if tok.kind == "OP" and tok.value in ("!", "-", "+", "++", "--"):
            self.pos += 1
            return UnaryExpr(tok.value, self.parse_unary(), tok.line)
        return self.parse_postfix()

    def parse_postfix(self) -> Any:
        expr = self.parse_primary()
        while True:
            tok = self.peek()
            if tok.kind == "PUNCT" and tok.value == ".":
                self.pos += 1
                mname = self.expect("IDENT").value
                self.expect("PUNCT", "(")
                args = self.parse_args()
                self.expect("PUNCT", ")")
                expr = MethodCallExpr(expr, mname, args, tok.line)
            elif tok.kind == "PUNCT" and tok.value == "[":
                self.pos += 1
                idx = self.parse_expr()
                self.expect("PUNCT", "]")
                expr = IndexExpr(expr, idx, tok.line)
            elif tok.kind == "OP" and tok.value in ("++", "--"):
                self.pos += 1
                expr = PostfixExpr(tok.value, expr, tok.line)
            else:
                break
        return expr

    def parse_args(self) -> List[Any]:
        args: List[Any] = []
        if self.peek().kind == "PUNCT" and self.peek().value == ")":
            return args
        while True:
            args.append(self.parse_expr())
            if not self.match("PUNCT", ","):
                break
        return args

    def parse_primary(self) -> Any:
        tok = self.peek()
        if tok.kind == "STRING":
            self.pos += 1
            return LiteralExpr("string", tok.value, tok.line)
        if tok.kind == "INT":
            self.pos += 1
            return LiteralExpr("int", tok.value, tok.line)
        if tok.kind == "FLOAT":
            self.pos += 1
            return LiteralExpr("float", tok.value, tok.line)
        if tok.kind == "IDENT" and tok.value == "true":
            self.pos += 1
            return LiteralExpr("bool", True, tok.line)
        if tok.kind == "IDENT" and tok.value == "false":
            self.pos += 1
            return LiteralExpr("bool", False, tok.line)
        if tok.kind == "IDENT" and tok.value == "null":
            self.pos += 1
            return LiteralExpr("null", None, tok.line)
        if tok.kind == "IDENT":
            self.pos += 1
            if self.match("PUNCT", "("):
                args = self.parse_args()
                self.expect("PUNCT", ")")
                return CallExpr(tok.value, args, tok.line)
            return IdentExpr(tok.value, tok.line)
        if tok.kind == "PUNCT" and tok.value == "(":
            self.pos += 1
            inner = self.parse_expr()
            self.expect("PUNCT", ")")
            return inner
        raise ParseError(f"L{tok.line}:{tok.col}: unexpected token {tok.kind} {tok.value!r}")


# ============================================================================
# PotPlayer api.txt Parser (for Part A allowlist + exact arity check)
# ============================================================================

def _count_param_arity(params_str: str) -> Tuple[int, int]:
    s = params_str.strip()
    if not s:
        return (0, 0)
    parts: List[str] = []
    depth = 0
    cur: List[str] = []
    in_str = False
    for ch in s:
        if ch == '"':
            in_str = not in_str
            cur.append(ch)
        elif not in_str and ch in "<([":
            depth += 1
            cur.append(ch)
        elif not in_str and ch in ">)]":
            depth -= 1
            cur.append(ch)
        elif not in_str and ch == "," and depth == 0:
            parts.append("".join(cur).strip())
            cur = []
        else:
            cur.append(ch)
    if cur:
        parts.append("".join(cur).strip())
    max_a = len(parts)
    min_a = sum(1 for p in parts if "=" not in p)
    return (min_a, max_a)


# Embedded PotPlayer api.txt allowlist & exact (min, max) arity tables so 100%
# of API/arity checks run on CI (e.g. GitHub Actions windows-latest) without
# PotPlayer installed. Cross-checked against live api.txt whenever available.
EMBEDDED_POTPLAYER_HOST_GLOBALS: Dict[str, List[Tuple[int, int]]] = {
    "HostGetAPIVersion": [(0, 0)],
    "HostOpenConsole": [(0, 0)],
    "HostPrintUTF8": [(1, 1)],
    "HostPrintUTF16": [(1, 1)],
    "HostGetVersion": [(0, 0)],
    "HostCheckVersion": [(3, 3)],
    "HostIsWin64": [(0, 0)],
    "HostSleep": [(1, 1)],
    "HostGetTickCount": [(0, 0)],
    "HostIncTimeOut": [(1, 1)],
    "HostCheckMediaFile": [(4, 4)],
    "HostFileExist": [(1, 1)],
    "HostFolderExist": [(1, 1)],
    "HostFolderCreate": [(1, 1)],
    "HostFolderDelete": [(1, 1)],
    "HostGetScriptFolder": [(0, 0)],
    "HostGetExtensionFolder": [(0, 0)],
    "HostGetTempFolder": [(0, 0)],
    "HostGetConfigFolder": [(0, 0)],
    "HostGetExecuteFolder": [(0, 0)],
    "HostGetExtension": [(1, 1)],
    "HostMBCSToUTF8": [(1, 2)],
    "HostMBCSToUTF16": [(1, 2)],
    "HostUTF8ToMBCS": [(1, 2)],
    "HostUTF16ToMBCS": [(1, 2)],
    "HostUTF8ToUTF16": [(1, 1)],
    "HostUTF16ToUTF8": [(1, 1)],
    "HostUrlGetString": [(1, 5)],
    "HostUrlGetStringWithAPI": [(1, 5)],
    "HostOpenHTTP": [(1, 5)],
    "HostOpenHTTPWithAPI": [(1, 5)],
    "HostGetContentHTTP": [(1, 1)],
    "HostGetHeaderHTTP": [(1, 1)],
    "HostGetStatusHTTP": [(1, 1)],
    "HostCloseHTTP": [(1, 1)],
    "HostFileOpen": [(1, 1)],
    "HostFileCreate": [(1, 1)],
    "HostFileDelete": [(1, 1)],
    "HostFileClose": [(1, 1)],
    "HostFileSeek": [(2, 3)],
    "HostFileLength": [(1, 1)],
    "HostFileSetLength": [(2, 2)],
    "HostFileReadBYTE": [(1, 1)],
    "HostFileReadWORD": [(1, 1)],
    "HostFileReadDWORD": [(1, 1)],
    "HostFileReadQWORD": [(1, 1)],
    "HostFileRead": [(2, 2)],
    "HostFileWriteBYTE": [(2, 2)],
    "HostFileWriteWORD": [(2, 2)],
    "HostFileWriteDWORD": [(2, 2)],
    "HostFileWriteQWORD": [(2, 2)],
    "HostFileWrite": [(2, 2)],
    "HostUrlEncode": [(1, 1)],
    "HostUrlDecode": [(1, 1)],
    "HostBase64Enc": [(1, 1)],
    "HostBase64Dec": [(1, 1)],
    "HostDecompress": [(1, 1)],
    "HostGzipCompress": [(1, 1)],
    "HostGzipDeflate": [(1, 1)],
    "HostHashMD5": [(1, 1)],
    "HostHashSHA": [(1, 1)],
    "HostHashSHA1": [(1, 1)],
    "HostHashSHA256": [(1, 1)],
    "HostHashSHA384": [(1, 1)],
    "HostHashSHA512": [(1, 1)],
    "HostCompareMovieName": [(2, 2)],
    "HostSaveString": [(2, 2)],
    "HostLoadString": [(1, 2)],
    "HostSaveInteger": [(2, 2)],
    "HostLoadInteger": [(1, 2)],
    "HostIso639LangName": [(0, 0)],
    "HostIso3166CtryName": [(0, 0)],
    "HostRegExpParse": [(2, 2), (3, 3)],
    "HostRegExpRemove": [(2, 2)],
    "HostFixFileName": [(1, 1)],
    "HostLoadLibrary": [(1, 1)],
    "HostGetProcAddress": [(2, 2)],
    "HostFreeLibrary": [(1, 1)],
    "HostCallProcAsync": [(2, 8)],
    "HostCallProcInt": [(2, 8)],
    "HostCallProcUIntPtr": [(2, 8)],
    "HostCallProcUInt64": [(2, 8)],
    "HostInt2UIntPtr": [(1, 1)],
    "HostUInt2UIntPtr": [(1, 1)],
    "HostString2UIntPtr": [(1, 1)],
    "HostUIntPtr2String": [(1, 1)],
    "HostExecuteProgram": [(2, 2)],
    "HostFormatBitrate": [(1, 1)],
    "HostSetUrlUserAgentHTTP": [(2, 2)],
    "HostSetUrlHeaderHTTP": [(2, 2)],
    "HostSetUrlRefererHTTP": [(2, 2)],
    "HostSetUrlCookieHTTP": [(2, 2)],
    "HostGetCookie": [(0, 0)],
    "HostMessageBox": [(1, 5)],
    "HostGetPlayingFileName": [(0, 0)],
    "HostGetPlayingTitle": [(0, 0)],
    "HostCreateThread": [(1, 2)],
    "HostWaitThread": [(1, 2)],
    "HostGetScriptFileName": [(0, 0)],
}

EMBEDDED_POTPLAYER_CLASS_METHODS: Dict[str, Dict[str, List[Tuple[int, int]]]] = {
    "string": {
        "replace": [(2, 2)],
        "Right": [(1, 1)],
        "Left": [(1, 1)],
        "TrimRight": [(0, 1)],
        "TrimLeft": [(0, 1)],
        "Trim": [(0, 1)],
        "MakeLower": [(0, 0)],
        "MakeUpper": [(0, 0)],
    },
    "JsonValue": {
        "isNull": [(0, 0)],
        "isBool": [(0, 0)],
        "isInt": [(0, 0)],
        "isUInt": [(0, 0)],
        "isInt64": [(0, 0)],
        "isUInt64": [(0, 0)],
        "isFloat": [(0, 0)],
        "isDouble": [(0, 0)],
        "isNumeric": [(0, 0)],
        "isIntegral": [(0, 0)],
        "isString": [(0, 0)],
        "isArray": [(0, 0)],
        "isObject": [(0, 0)],
        "canString": [(0, 0)],
        "asInt": [(0, 0)],
        "asUInt": [(0, 0)],
        "asInt64": [(0, 0)],
        "asUInt64": [(0, 0)],
        "asFloat": [(0, 0)],
        "asDouble": [(0, 0)],
        "asBool": [(0, 0)],
        "asString": [(0, 0)],
        "size": [(0, 0)],
        "getKeys": [(0, 0)],
    },
    "JsonReader": {
        "parse": [(2, 2)],
    },
}


def parse_potplayer_api_txt(path: Path) -> Tuple[Dict[str, List[Tuple[int, int]]], Dict[str, Dict[str, List[Tuple[int, int]]]]]:
    """
    Parses PotPlayer api.txt into:
      global_funcs: name -> [(min_arity, max_arity), ...]
      class_methods: class_name -> method_name -> [(min_arity, max_arity), ...]
    """
    text = path.read_text(encoding="utf-8", errors="replace")
    global_funcs: Dict[str, List[Tuple[int, int]]] = {}
    class_methods: Dict[str, Dict[str, List[Tuple[int, int]]]] = {}

    section = "none"
    current_class: Optional[str] = None

    func_sig_re = re.compile(
        r"^(?!\s)(?:[\w<>@:\s]+\s+)?(Host[A-Za-z0-9_]+)\s*\(([^)]*)\)\s*$"
    )
    method_sig_re = re.compile(
        r"^\t(?:[\w<>@:\s]+\s+)?@?([A-Za-z_][A-Za-z0-9_]*)\s*\(([^)]*)\)\s*(?:const)?\s*$"
    )

    for raw_line in text.splitlines():
        line = raw_line.rstrip("\r\n")
        if "PotPlayer's builtin API" in line:
            section = "globals"
            current_class = None
            continue
        if "PotPlayer's builtin class" in line:
            section = "classes"
            current_class = None
            continue
        if "MediaPlayParse MetaData" in line or "Web page messages" in line:
            section = "other"
            current_class = None
            continue

        if section == "globals":
            m = func_sig_re.match(line)
            if m:
                fname, params = m.group(1), m.group(2)
                global_funcs.setdefault(fname, []).append(_count_param_arity(params))
        elif section == "classes":
            if line.startswith("------") and not line.startswith("--------"):
                cname = line.lstrip("-").strip()
                if cname:
                    current_class = cname
                    class_methods.setdefault(current_class, {})
                continue
            if line.startswith("------------------------"):
                cname = line.lstrip("-").strip()
                if cname in ("string", "IniFile", "FileVersion", "HttpClient", "FileIO", "Mutex", "LockGuard", "UniqueLock", "CondVar", "Event"):
                    current_class = cname
                    class_methods.setdefault(current_class, {})
                else:
                    current_class = None
                continue
            if current_class is not None:
                m = method_sig_re.match(line)
                if m:
                    mname, params = m.group(1), m.group(2)
                    class_methods[current_class].setdefault(mname, []).append(_count_param_arity(params))

    return global_funcs, class_methods


# ============================================================================
# AngelScript Runtime & Interpreter (for Part B)
# ============================================================================

class ASString:
    """Byte-oriented string matching PotPlayer's AngelScript std::string."""

    def __init__(self, val: bytes = b"") -> None:
        if isinstance(val, str):
            val = val.encode("utf-8")
        elif isinstance(val, ASString):
            val = val.val
        self.val: bytes = val

    def copy(self) -> "ASString":
        return ASString(self.val)

    def to_str(self) -> str:
        return self.val.decode("utf-8", errors="replace")

    def empty(self) -> bool:
        return len(self.val) == 0

    def isEmpty(self) -> bool:
        return len(self.val) == 0

    def length(self) -> int:
        return len(self.val)

    def substr(self, start: int = 0, count: int = -1) -> "ASString":
        start = int(start)
        count = int(count)
        if start < 0 or start >= len(self.val):
            return ASString(b"")
        if count < 0:
            return ASString(self.val[start:])
        return ASString(self.val[start:start + count])

    def find(self, needle: "ASString", start: int = 0) -> int:
        start = int(start)
        if start < 0 or start > len(self.val):
            return -1
        return self.val.find(needle.val, start)

    def findFirst(self, needle: "ASString", start: int = 0) -> int:
        return self.find(needle, start)

    def findLast(self, needle: "ASString", start: int = -1) -> int:
        if start < 0 or start >= len(self.val):
            return self.val.rfind(needle.val)
        return self.val.rfind(needle.val, 0, start + len(needle.val))

    def replace(self, old: "ASString", new: "ASString") -> int:
        if not old.val:
            return 0
        cnt = self.val.count(old.val)
        if cnt:
            self.val = self.val.replace(old.val, new.val)
        return cnt

    def Trim(self, chars: Optional["ASString"] = None) -> "ASString":
        strip_chars = chars.val if (chars is not None and chars.val) else b" "
        self.val = self.val.strip(strip_chars)
        return self.copy()

    def TrimLeft(self, chars: Optional["ASString"] = None) -> "ASString":
        strip_chars = chars.val if (chars is not None and chars.val) else b" "
        self.val = self.val.lstrip(strip_chars)
        return self.copy()

    def TrimRight(self, chars: Optional["ASString"] = None) -> "ASString":
        strip_chars = chars.val if (chars is not None and chars.val) else b" "
        self.val = self.val.rstrip(strip_chars)
        return self.copy()

    def Left(self, count: int) -> "ASString":
        count = int(count)
        return ASString(b"" if count <= 0 else self.val[:count])

    def Right(self, count: int) -> "ASString":
        count = int(count)
        return ASString(b"" if count <= 0 else self.val[-count:])

    def __repr__(self) -> str:
        return f"ASString({self.val!r})"


class ASArray:
    def __init__(self, items: Optional[List[Any]] = None) -> None:
        self.items: List[Any] = list(items) if items is not None else []

    def copy(self) -> "ASArray":
        return ASArray([x.copy() if isinstance(x, (ASString, ASArray)) else x for x in self.items])

    def size(self) -> int:
        return len(self.items)

    def length(self) -> int:
        return len(self.items)

    def isEmpty(self) -> bool:
        return len(self.items) == 0

    def insertLast(self, val: Any) -> None:
        self.items.append(val.copy() if isinstance(val, (ASString, ASArray)) else val)

    def removeAt(self, idx: int) -> None:
        del self.items[int(idx)]

    def erase(self, idx: int) -> None:
        del self.items[int(idx)]

    def removeLast(self) -> None:
        self.items.pop()

    def resize(self, n: int) -> None:
        n = int(n)
        if n < len(self.items):
            del self.items[n:]
        else:
            while len(self.items) < n:
                self.items.append(ASString(b""))


INT_ARRAY_TYPES = {
    "int", "uint", "int8", "uint8", "int16", "uint16",
    "int32", "uint32", "int64", "uint64", "intptr", "uintptr",
}


class ASIntArray(ASArray):
    def copy(self) -> "ASIntArray":
        return ASIntArray(list(self.items))

    def insertLast(self, val: Any) -> None:
        self.items.append(int(val))

    def resize(self, n: int) -> None:
        n = int(n)
        if n < len(self.items):
            del self.items[n:]
        else:
            while len(self.items) < n:
                self.items.append(0)


class ASJsonValue:
    def __init__(self, data: Any = None) -> None:
        self.data = data

    def copy(self) -> "ASJsonValue":
        return ASJsonValue(self.data)

    def isNull(self) -> bool:
        return self.data is None

    def isBool(self) -> bool:
        return isinstance(self.data, bool)

    def isInt(self) -> bool:
        return isinstance(self.data, int) and not isinstance(self.data, bool) and -2147483648 <= self.data <= 2147483647

    def isUInt(self) -> bool:
        return isinstance(self.data, int) and not isinstance(self.data, bool) and 0 <= self.data <= 4294967295

    def isInt64(self) -> bool:
        return isinstance(self.data, int) and not isinstance(self.data, bool) and -9223372036854775808 <= self.data <= 9223372036854775807

    def isUInt64(self) -> bool:
        return isinstance(self.data, int) and not isinstance(self.data, bool) and 0 <= self.data <= 18446744073709551615

    def isFloat(self) -> bool:
        return isinstance(self.data, float)

    def isDouble(self) -> bool:
        return isinstance(self.data, float)

    def isNumeric(self) -> bool:
        return (isinstance(self.data, (int, float)) and not isinstance(self.data, bool))

    def isIntegral(self) -> bool:
        return isinstance(self.data, int) and not isinstance(self.data, bool)

    def isString(self) -> bool:
        return isinstance(self.data, str)

    def isArray(self) -> bool:
        return isinstance(self.data, list)

    def isObject(self) -> bool:
        return isinstance(self.data, dict)

    def canString(self) -> bool:
        return isinstance(self.data, (str, int, float, bool))

    def asInt(self) -> int:
        if isinstance(self.data, bool):
            return 1 if self.data else 0
        if isinstance(self.data, (int, float)):
            return int(self.data)
        return 0

    def asUInt(self) -> int:
        if isinstance(self.data, bool):
            return 1 if self.data else 0
        if isinstance(self.data, (int, float)):
            return int(self.data)
        return 0

    def asInt64(self) -> int:
        return self.asInt()

    def asUInt64(self) -> int:
        return self.asUInt()

    def asDouble(self) -> float:
        if isinstance(self.data, (int, float)) and not isinstance(self.data, bool):
            return float(self.data)
        return 0.0

    def asFloat(self) -> float:
        return self.asDouble()

    def asBool(self) -> bool:
        return bool(self.data)

    def asString(self) -> ASString:
        if isinstance(self.data, str):
            return ASString(self.data.encode("utf-8"))
        if isinstance(self.data, bool):
            return ASString(b"true" if self.data else b"false")
        if isinstance(self.data, (int, float)):
            return ASString(str(self.data).encode("ascii"))
        return ASString(b"")

    def size(self) -> int:
        if isinstance(self.data, (list, dict)):
            return len(self.data)
        return 0

    def getKeys(self) -> ASArray:
        if isinstance(self.data, dict):
            return ASArray([ASString(k.encode("utf-8")) for k in self.data.keys()])
        return ASArray()

    def get_index(self, idx: Any) -> "ASJsonValue":
        if isinstance(idx, ASString):
            if isinstance(self.data, dict):
                key = idx.val.decode("utf-8", errors="replace")
                if key in self.data:
                    return ASJsonValue(self.data[key])
            return ASJsonValue(None)
        if isinstance(idx, int):
            if isinstance(self.data, list) and 0 <= idx < len(self.data):
                return ASJsonValue(self.data[idx])
            return ASJsonValue(None)
        return ASJsonValue(None)


def _reject_json_constant(value: str) -> Any:
    raise ValueError(f"Invalid JSON constant: {value}")


class ASJsonReader:
    def parse(self, raw: ASString, out_box: "VarBox") -> bool:
        try:
            text = raw.val.decode("utf-8")
            parsed = json.loads(text, parse_constant=_reject_json_constant)
            out_box.val = ASJsonValue(parsed)
            return True
        except Exception:
            out_box.val = ASJsonValue(None)
            return False


class VarBox:
    def __init__(self, val: Any) -> None:
        self.val = val


class ReturnSignal(Exception):
    def __init__(self, value: Any) -> None:
        self.value = value


class BreakSignal(Exception):
    pass


class ContinueSignal(Exception):
    pass


def default_value_for_type(tname: str) -> Any:
    if tname == "string":
        return ASString(b"")
    if tname == "bool":
        return False
    if tname in ("int", "uint", "int64", "uint64", "uintptr", "intptr"):
        return 0
    if tname in ("double", "float"):
        return 0.0
    if tname.startswith("array<") and tname.endswith(">"):
        inner = tname[6:-1].strip()
        if inner in INT_ARRAY_TYPES:
            return ASIntArray()
        return ASArray()
    if tname == "JsonValue":
        return ASJsonValue(None)
    if tname == "JsonReader":
        return ASJsonReader()
    return None


def coerce_value_for_type(tname: str, val: Any) -> Any:
    if tname.startswith("array<") and tname.endswith(">"):
        inner = tname[6:-1].strip()
        if inner in INT_ARRAY_TYPES and isinstance(val, ASArray) and not isinstance(val, ASIntArray):
            return ASIntArray([int(x) for x in val.items])
    return val


def clone_value(val: Any) -> Any:
    if isinstance(val, (ASString, ASArray, ASJsonValue)):
        return val.copy()
    return val


@dataclass
class HttpRecord:
    url: str
    user_agent: str
    header: str
    post_data: str
    no_cookie: bool
    closed: bool = False


class ASInterpreter:
    def __init__(self, program: Program) -> None:
        self.program = program
        self.functions: Dict[str, FuncDecl] = {f.name: f for f in program.functions}
        self.globals: Dict[str, VarBox] = {}
        self.http_calls: List[HttpRecord] = []
        self._http_handles: Dict[int, Tuple[bytes, int, HttpRecord]] = {}
        self._next_handle = 1
        self._http_handler: Optional[Callable[[str, str, str, str, bool], Tuple[int, bytes, int]]] = None
        self.console_opened = False
        self.timeouts: List[int] = []
        self._init_globals()
        self._initial_snapshot = {k: clone_value(v.val) for k, v in self.globals.items()}

    def _init_globals(self) -> None:
        self.globals = {}
        for g in self.program.globals:
            if g.init_expr is not None:
                val = self._eval(g.init_expr, [])
            else:
                val = default_value_for_type(g.type_name)
            val = coerce_value_for_type(g.type_name, val)
            self.globals[g.name] = VarBox(clone_value(val))

    def reset(self) -> None:
        self.globals = {k: VarBox(clone_value(v)) for k, v in self._initial_snapshot.items()}
        self.http_calls = []
        self._http_handles = {}
        self._next_handle = 1
        self._http_handler = None
        self.console_opened = False
        self.timeouts = []

    def set_global(self, name: str, val: Any) -> None:
        if isinstance(val, str):
            val = ASString(val.encode("utf-8"))
        elif isinstance(val, bytes):
            val = ASString(val)
        self.globals[name].val = val

    def get_global(self, name: str) -> Any:
        v = self.globals[name].val
        if isinstance(v, ASString):
            return v.to_str()
        if isinstance(v, ASArray):
            return [x.to_str() if isinstance(x, ASString) else x for x in v.items]
        return v

    def set_http_responses(self, responses: Sequence[Tuple[int, Any]]) -> None:
        """
        Queue of (status, body) pairs. If status == -1, HostOpenHTTP returns 0.
        body may be str or bytes.
        """
        queue = list(responses)

        def handler(url: str, ua: str, header: str, post: str, no_cookie: bool) -> Tuple[int, bytes, int]:
            if not queue:
                return (1, b"", 500)
            st, body = queue.pop(0)
            if st == -1:
                return (0, b"", 0)
            b = body.encode("utf-8") if isinstance(body, str) else body
            return (1, b, st)

        self._http_handler = handler

    def _lookup_box(self, name: str, scopes: List[Dict[str, VarBox]]) -> VarBox:
        for sc in reversed(scopes):
            if name in sc:
                return sc[name]
        if name in self.globals:
            return self.globals[name]
        raise KeyError(f"Undefined variable: {name}")

    def call_func(self, name: str, *args: Any) -> Any:
        """
        Python-friendly wrapper to invoke an AngelScript function.
        Pass VarBox instances for &out / &inout (or Translate &in) to inspect mutations.
        Plain str/bytes are wrapped as ASString; plain list wrapped as ASArray.
        """
        if name not in self.functions:
            raise KeyError(f"Undefined AS function: {name}")
        fdecl = self.functions[name]
        arg_boxes: List[Optional[VarBox]] = []
        arg_vals: List[Any] = []
        for a in args:
            if isinstance(a, VarBox):
                arg_boxes.append(a)
                arg_vals.append(a.val)
            else:
                if isinstance(a, str):
                    v: Any = ASString(a.encode("utf-8"))
                elif isinstance(a, bytes):
                    v = ASString(a)
                elif isinstance(a, list):
                    v = ASArray([ASString(x.encode("utf-8")) if isinstance(x, str) else x for x in a])
                else:
                    v = a
                arg_boxes.append(None)
                arg_vals.append(v)
        res = self._invoke_user_func(fdecl, arg_vals, arg_boxes)
        if isinstance(res, ASString):
            return res.to_str()
        return res

    def _invoke_user_func(
        self,
        fdecl: FuncDecl,
        arg_vals: List[Any],
        arg_boxes: List[Optional[VarBox]],
    ) -> Any:
        local_scope: Dict[str, VarBox] = {}
        for idx, p in enumerate(fdecl.params):
            if idx < len(arg_vals):
                if p.ref_mode is not None and not p.is_const and arg_boxes[idx] is not None:
                    local_scope[p.name] = arg_boxes[idx]  # type: ignore[assignment]
                else:
                    local_scope[p.name] = VarBox(clone_value(arg_vals[idx]))
            elif p.default_expr is not None:
                local_scope[p.name] = VarBox(clone_value(self._eval(p.default_expr, [])))
            else:
                raise TypeError(f"{fdecl.name}: missing argument {p.name}")

        try:
            self._exec_block(fdecl.body, [local_scope])
        except ReturnSignal as rs:
            return rs.value
        return default_value_for_type(fdecl.return_type) if fdecl.return_type != "void" else None

    def _exec_block(self, block: BlockStmt, scopes: List[Dict[str, VarBox]]) -> None:
        scopes.append({})
        try:
            for st in block.stmts:
                self._exec_stmt(st, scopes)
        finally:
            scopes.pop()

    def _exec_stmt(self, stmt: Any, scopes: List[Dict[str, VarBox]]) -> None:
        if isinstance(stmt, BlockStmt):
            self._exec_block(stmt, scopes)
        elif isinstance(stmt, VarDeclStmt):
            for item in stmt.items:
                if item.init_expr is not None:
                    val = clone_value(self._eval(item.init_expr, scopes))
                else:
                    val = default_value_for_type(stmt.type_name)
                val = coerce_value_for_type(stmt.type_name, val)
                scopes[-1][item.name] = VarBox(val)
        elif isinstance(stmt, ExprStmt):
            self._eval(stmt.expr, scopes)
        elif isinstance(stmt, IfStmt):
            if self._truthy(self._eval(stmt.cond, scopes)):
                self._exec_stmt(stmt.then_branch, scopes)
            elif stmt.else_branch is not None:
                self._exec_stmt(stmt.else_branch, scopes)
        elif isinstance(stmt, WhileStmt):
            guard = 0
            while self._truthy(self._eval(stmt.cond, scopes)):
                guard += 1
                if guard > 200000:
                    raise RuntimeError(f"Infinite while loop at line {stmt.line}")
                try:
                    self._exec_stmt(stmt.body, scopes)
                except BreakSignal:
                    break
                except ContinueSignal:
                    continue
        elif isinstance(stmt, ForStmt):
            scopes.append({})
            try:
                if stmt.init is not None:
                    if isinstance(stmt.init, VarDeclStmt):
                        self._exec_stmt(stmt.init, scopes)
                    else:
                        self._eval(stmt.init, scopes)
                guard = 0
                while stmt.cond is None or self._truthy(self._eval(stmt.cond, scopes)):
                    guard += 1
                    if guard > 200000:
                        raise RuntimeError(f"Infinite for loop at line {stmt.line}")
                    try:
                        self._exec_stmt(stmt.body, scopes)
                    except BreakSignal:
                        break
                    except ContinueSignal:
                        pass
                    if stmt.update is not None:
                        self._eval(stmt.update, scopes)
            finally:
                scopes.pop()
        elif isinstance(stmt, ReturnStmt):
            val = clone_value(self._eval(stmt.expr, scopes)) if stmt.expr is not None else None
            raise ReturnSignal(val)
        elif isinstance(stmt, BreakStmt):
            raise BreakSignal()
        elif isinstance(stmt, ContinueStmt):
            raise ContinueSignal()
        else:
            raise RuntimeError(f"Unsupported stmt: {stmt}")

    def _truthy(self, val: Any) -> bool:
        if isinstance(val, bool):
            return val
        if isinstance(val, (int, float)):
            return val != 0
        return bool(val)

    def _eval_lvalue(self, expr: Any, scopes: List[Dict[str, VarBox]]) -> Tuple[Callable[[], Any], Callable[[Any], None]]:
        if isinstance(expr, IdentExpr):
            box = self._lookup_box(expr.name, scopes)
            return (lambda: box.val, lambda v: setattr(box, "val", clone_value(v)))
        if isinstance(expr, IndexExpr):
            target = self._eval(expr.target, scopes)
            idx = int(self._eval(expr.index, scopes))
            if isinstance(target, ASArray):
                return (
                    lambda: target.items[idx],
                    lambda v: target.items.__setitem__(idx, clone_value(v)),
                )
        raise RuntimeError(f"Invalid assignment target at line {expr.line}")

    def _eval(self, expr: Any, scopes: List[Dict[str, VarBox]]) -> Any:
        if isinstance(expr, LiteralExpr):
            if expr.kind == "string":
                return ASString(expr.value)
            return expr.value

        if isinstance(expr, ArrayInitExpr):
            return ASArray([clone_value(self._eval(e, scopes)) for e in expr.elements])

        if isinstance(expr, IdentExpr):
            return self._lookup_box(expr.name, scopes).val

        if isinstance(expr, UnaryExpr):
            if expr.op in ("++", "--"):
                getter, setter = self._eval_lvalue(expr.operand, scopes)
                cur = getter()
                nv = cur + 1 if expr.op == "++" else cur - 1
                setter(nv)
                return nv
            v = self._eval(expr.operand, scopes)
            if expr.op == "!":
                return not self._truthy(v)
            if expr.op == "-":
                return -v
            if expr.op == "+":
                return +v
            raise RuntimeError(f"Unknown unary op {expr.op}")

        if isinstance(expr, PostfixExpr):
            getter, setter = self._eval_lvalue(expr.operand, scopes)
            cur = getter()
            nv = cur + 1 if expr.op == "++" else cur - 1
            setter(nv)
            return cur

        if isinstance(expr, TernaryExpr):
            if self._truthy(self._eval(expr.cond, scopes)):
                return self._eval(expr.then_expr, scopes)
            return self._eval(expr.else_expr, scopes)

        if isinstance(expr, AssignExpr):
            getter, setter = self._eval_lvalue(expr.target, scopes)
            rhs = self._eval(expr.value, scopes)
            if expr.op == "=":
                setter(rhs)
                return getter()
            lhs = getter()
            if expr.op == "+=":
                if isinstance(lhs, ASString) and isinstance(rhs, ASString):
                    lhs.val = lhs.val + rhs.val
                    return lhs
                nv = lhs + rhs
                setter(nv)
                return nv
            if expr.op == "-=":
                nv = lhs - rhs
                setter(nv)
                return nv
            if expr.op == "*=":
                nv = lhs * rhs
                setter(nv)
                return nv
            if expr.op == "/=":
                nv = int(lhs / rhs) if isinstance(lhs, int) and isinstance(rhs, int) else lhs / rhs
                setter(nv)
                return nv
            if expr.op == "%=":
                nv = int(math.fmod(lhs, rhs)) if isinstance(lhs, int) and isinstance(rhs, int) else math.fmod(lhs, rhs)
                setter(nv)
                return nv
            raise RuntimeError(f"Unknown assign op {expr.op}")

        if isinstance(expr, BinaryExpr):
            if expr.op == "&&":
                if not self._truthy(self._eval(expr.left, scopes)):
                    return False
                return self._truthy(self._eval(expr.right, scopes))
            if expr.op == "||":
                if self._truthy(self._eval(expr.left, scopes)):
                    return True
                return self._truthy(self._eval(expr.right, scopes))

            l = self._eval(expr.left, scopes)
            r = self._eval(expr.right, scopes)
            if isinstance(l, ASString) and isinstance(r, ASString):
                if expr.op == "+":
                    return ASString(l.val + r.val)
                if expr.op == "==":
                    return l.val == r.val
                if expr.op == "!=":
                    return l.val != r.val
                if expr.op == "<":
                    return l.val < r.val
                if expr.op == "<=":
                    return l.val <= r.val
                if expr.op == ">":
                    return l.val > r.val
                if expr.op == ">=":
                    return l.val >= r.val
            if expr.op == "+":
                return l + r
            if expr.op == "-":
                return l - r
            if expr.op == "*":
                return l * r
            if expr.op == "/":
                if isinstance(l, int) and isinstance(r, int):
                    return int(l / r)
                return l / r
            if expr.op == "%":
                if isinstance(l, int) and isinstance(r, int):
                    return int(math.fmod(l, r))
                return math.fmod(l, r)
            if expr.op == "==":
                return l == r
            if expr.op == "!=":
                return l != r
            if expr.op == "<":
                return l < r
            if expr.op == "<=":
                return l <= r
            if expr.op == ">":
                return l > r
            if expr.op == ">=":
                return l >= r
            raise RuntimeError(f"Unsupported binary op {expr.op} on {type(l)}, {type(r)}")

        if isinstance(expr, IndexExpr):
            target = self._eval(expr.target, scopes)
            idx = self._eval(expr.index, scopes)
            if isinstance(target, ASArray):
                return target.items[int(idx)]
            if isinstance(target, ASJsonValue):
                return target.get_index(idx)
            if isinstance(target, ASString):
                return target.val[int(idx)]
            raise RuntimeError(f"Cannot index {type(target)} at line {expr.line}")

        if isinstance(expr, MethodCallExpr):
            recv = self._eval(expr.receiver, scopes)
            if isinstance(recv, ASJsonReader) and expr.method == "parse":
                raw = self._eval(expr.args[0], scopes)
                out_box = self._lookup_box(expr.args[1].name, scopes)
                return recv.parse(raw, out_box)
            args = [self._eval(a, scopes) for a in expr.args]
            method = getattr(recv, expr.method)
            return method(*args)

        if isinstance(expr, CallExpr):
            name = expr.callee
            if name in self.functions:
                fdecl = self.functions[name]
                arg_vals: List[Any] = []
                arg_boxes: List[Optional[VarBox]] = []
                for idx, a in enumerate(expr.args):
                    p = fdecl.params[idx] if idx < len(fdecl.params) else None
                    if p is not None and p.ref_mode is not None and not p.is_const and isinstance(a, IdentExpr):
                        box = self._lookup_box(a.name, scopes)
                        arg_boxes.append(box)
                        arg_vals.append(box.val)
                    else:
                        arg_boxes.append(None)
                        arg_vals.append(self._eval(a, scopes))
                return self._invoke_user_func(fdecl, arg_vals, arg_boxes)
            return self._call_builtin(name, [self._eval(a, scopes) for a in expr.args])

        raise RuntimeError(f"Unsupported expr: {expr}")

    def _call_builtin(self, name: str, args: List[Any]) -> Any:
        if name == "formatInt":
            return ASString(str(int(args[0])).encode("ascii"))
        if name == "formatUInt":
            val = int(args[0])
            if val < 0:
                val = val & 0xFFFFFFFFFFFFFFFF
            text = str(val)
            if len(args) > 2:
                width = int(args[2])
                if width > len(text):
                    text = text.zfill(width)
            return ASString(text.encode("ascii"))
        if name == "HostOpenConsole":
            self.console_opened = True
            return None
        if name == "HostIncTimeOut":
            self.timeouts.append(int(args[0]))
            return None
        if name == "HostOpenHTTP":
            url = args[0].to_str()
            ua = args[1].to_str() if len(args) > 1 else ""
            hdr = args[2].to_str() if len(args) > 2 else ""
            post = args[3].to_str() if len(args) > 3 else ""
            no_cookie = bool(args[4]) if len(args) > 4 else False
            rec = HttpRecord(url, ua, hdr, post, no_cookie, closed=False)
            self.http_calls.append(rec)
            if self._http_handler is None:
                return 0
            ok, body, status = self._http_handler(url, ua, hdr, post, no_cookie)
            if not ok:
                return 0
            h = self._next_handle
            self._next_handle += 1
            self._http_handles[h] = (body, status, rec)
            return h
        if name == "HostGetContentHTTP":
            h = int(args[0])
            body, _, _ = self._http_handles[h]
            return ASString(body)
        if name == "HostGetStatusHTTP":
            h = int(args[0])
            _, status, _ = self._http_handles[h]
            return status
        if name == "HostCloseHTTP":
            h = int(args[0])
            if h in self._http_handles:
                self._http_handles[h][2].closed = True
            return None
        raise RuntimeError(f"Unknown builtin function: {name}")


# ============================================================================
# Part A: Static, Encoding, Lexer, API/Arity & Invariant Checks
# ============================================================================

def walk_ast(node: Any, visitor: Callable[[Any], None]) -> None:
    if node is None:
        return
    visitor(node)
    if isinstance(node, Program):
        for g in node.globals:
            walk_ast(g, visitor)
        for f in node.functions:
            walk_ast(f, visitor)
    elif isinstance(node, GlobalVarDecl):
        walk_ast(node.init_expr, visitor)
    elif isinstance(node, FuncDecl):
        for p in node.params:
            walk_ast(p.default_expr, visitor)
        walk_ast(node.body, visitor)
    elif isinstance(node, BlockStmt):
        for s in node.stmts:
            walk_ast(s, visitor)
    elif isinstance(node, VarDeclStmt):
        for it in node.items:
            walk_ast(it.init_expr, visitor)
    elif isinstance(node, IfStmt):
        walk_ast(node.cond, visitor)
        walk_ast(node.then_branch, visitor)
        walk_ast(node.else_branch, visitor)
    elif isinstance(node, WhileStmt):
        walk_ast(node.cond, visitor)
        walk_ast(node.body, visitor)
    elif isinstance(node, ForStmt):
        walk_ast(stmt_init := node.init, visitor)
        walk_ast(node.cond, visitor)
        walk_ast(node.update, visitor)
        walk_ast(node.body, visitor)
    elif isinstance(node, ReturnStmt):
        walk_ast(node.expr, visitor)
    elif isinstance(node, ExprStmt):
        walk_ast(node.expr, visitor)
    elif isinstance(node, ArrayInitExpr):
        for e in node.elements:
            walk_ast(e, visitor)
    elif isinstance(node, (UnaryExpr, PostfixExpr)):
        walk_ast(node.operand, visitor)
    elif isinstance(node, BinaryExpr):
        walk_ast(node.left, visitor)
        walk_ast(node.right, visitor)
    elif isinstance(node, TernaryExpr):
        walk_ast(node.cond, visitor)
        walk_ast(node.then_expr, visitor)
        walk_ast(node.else_expr, visitor)
    elif isinstance(node, AssignExpr):
        walk_ast(node.target, visitor)
        walk_ast(node.value, visitor)
    elif isinstance(node, CallExpr):
        for a in node.args:
            walk_ast(a, visitor)
    elif isinstance(node, MethodCallExpr):
        walk_ast(node.receiver, visitor)
        for a in node.args:
            walk_ast(a, visitor)
    elif isinstance(node, IndexExpr):
        walk_ast(node.target, visitor)
        walk_ast(node.index, visitor)


def run_part_a(suite: Suite) -> Tuple[Optional[Program], str]:
    # 1. Strict UTF-8 without BOM + pure LF across ALL git ls-files
    proc = subprocess.run(
        ["git", "-C", str(REPO_DIR), "ls-files", "-z"],
        capture_output=True,
        check=True,
    )
    tracked_files = [p.decode("utf-8") for p in proc.stdout.split(b"\x00") if p]
    suite.check("PartA-Encoding", "git ls-files non-empty", len(tracked_files) > 0, "no tracked files")

    encoding_issues: List[str] = []
    for rel in tracked_files:
        fpath = REPO_DIR / rel
        raw = fpath.read_bytes()
        if raw.startswith(b"\xef\xbb\xbf"):
            encoding_issues.append(f"{rel}: has UTF-8 BOM")
        try:
            raw.decode("utf-8")
        except UnicodeDecodeError as e:
            encoding_issues.append(f"{rel}: invalid UTF-8 ({e})")
        if b"\r\n" in raw:
            encoding_issues.append(f"{rel}: contains CRLF ({raw.count(b'\\r\\n')})")
        elif b"\r" in raw:
            encoding_issues.append(f"{rel}: contains bare CR ({raw.count(b'\\r')})")

    suite.check(
        "PartA-Encoding",
        f"All {len(tracked_files)} tracked files strict UTF-8 no-BOM pure-LF",
        len(encoding_issues) == 0,
        "; ".join(encoding_issues),
    )

    as_source = AS_FILE.read_text(encoding="utf-8")
    tokens, lex_errors, char_lits = lex_angelscript(as_source)

    suite.check("PartA-Lexer", "Valid string escapes and tokens", len(lex_errors) == 0, "; ".join(lex_errors[:5]))

    # Balanced {}, (), []
    stack: List[Tuple[str, int, int]] = []
    pairs = {"{": "}", "(": ")", "[": "]"}
    closing = {v: k for k, v in pairs.items()}
    balance_errors: List[str] = []
    for t in tokens:
        if t.kind == "PUNCT" and t.value in pairs:
            stack.append((t.value, t.line, t.col))
        elif t.kind == "PUNCT" and t.value in closing:
            if not stack or stack[-1][0] != closing[t.value]:
                balance_errors.append(f"L{t.line}:{t.col}: unmatched {t.value}")
            else:
                stack.pop()
    for op, ln, cl in stack:
        balance_errors.append(f"L{ln}:{cl}: unclosed {op}")
    suite.check("PartA-Lexer", "Balanced {}, (), []", len(balance_errors) == 0, "; ".join(balance_errors[:5]))

    # 0 .MakeLower() / .MakeUpper()
    bad_case_calls: List[str] = []
    for idx, t in enumerate(tokens):
        if t.kind == "PUNCT" and t.value == "." and idx + 1 < len(tokens):
            nxt = tokens[idx + 1]
            if nxt.kind == "IDENT" and nxt.value in ("MakeLower", "MakeUpper"):
                bad_case_calls.append(f"L{nxt.line}: .{nxt.value}")
    suite.check("PartA-Lexer", "0 .MakeLower() / .MakeUpper()", len(bad_case_calls) == 0, ", ".join(bad_case_calls))

    # 0 uint8
    uint8_hits = [f"L{t.line}" for t in tokens if t.kind == "IDENT" and t.value == "uint8"]
    suite.check("PartA-Lexer", "0 uint8 tokens", len(uint8_hits) == 0, ", ".join(uint8_hits))

    # 0 C-style char literals
    char_hits = [f"L{t.line}:{t.raw}" for t in char_lits]
    suite.check("PartA-Lexer", "0 C-style char literals", len(char_hits) == 0, ", ".join(char_hits))

    # Parse AST
    program: Optional[Program] = None
    try:
        program = Parser(tokens).parse_program()
        suite.check("PartA-Parser", "Parse AngelScript AST cleanly", True)
    except ParseError as e:
        suite.check("PartA-Parser", "Parse AngelScript AST cleanly", False, str(e))
        return None, as_source

    # 0 &inout/&out calls passing &in SrcLang / DstLang
    func_map = {f.name: f for f in program.functions}
    bad_ref_passes: List[str] = []
    for f in program.functions:
        in_params = {p.name for p in f.params if p.ref_mode == "in"}
        if not in_params:
            continue

        def check_ref_call(node: Any) -> None:
            if isinstance(node, CallExpr) and node.callee in func_map:
                callee = func_map[node.callee]
                for idx, arg in enumerate(node.args):
                    if idx < len(callee.params):
                        param = callee.params[idx]
                        if param.ref_mode in ("inout", "out") and isinstance(arg, IdentExpr) and arg.name in in_params:
                            bad_ref_passes.append(
                                f"L{node.line}: {f.name} passes &in '{arg.name}' to {callee.name} &{param.ref_mode} '{param.name}'"
                            )

        walk_ast(f.body, check_ref_call)
    suite.check(
        "PartA-Types",
        "0 &inout/&out calls passing &in SrcLang/DstLang",
        len(bad_ref_passes) == 0,
        "; ".join(bad_ref_passes),
    )

    # Verify ALL function & method calls and arities using the embedded PotPlayer
    # api.txt table (always runs on CI with 0 skipped checks) and cross-check
    # live api.txt whenever PotPlayer is installed locally.
    def build_allowlists(
        host_globals: Dict[str, List[Tuple[int, int]]],
        api_classes: Dict[str, Dict[str, List[Tuple[int, int]]]],
    ) -> Tuple[Dict[str, List[Tuple[int, int]]], Dict[str, Dict[str, List[Tuple[int, int]]]]]:
        allowed_g: Dict[str, List[Tuple[int, int]]] = {}
        for fname, arities in host_globals.items():
            allowed_g[fname] = list(arities)
        # Standard AngelScript string formatting builtins
        allowed_g["formatInt"] = [(1, 3)]
        allowed_g["formatUInt"] = [(1, 3)]
        allowed_g["formatFloat"] = [(1, 4)]

        for f in program.functions:
            min_a = sum(1 for p in f.params if p.default_expr is None)
            max_a = len(f.params)
            allowed_g.setdefault(f.name, []).append((min_a, max_a))

        allowed_m: Dict[str, Dict[str, List[Tuple[int, int]]]] = {
            "string": {
                "empty": [(0, 0)],
                "isEmpty": [(0, 0)],
                "length": [(0, 0)],
                "substr": [(0, 2)],
                "find": [(1, 2)],
                "findFirst": [(1, 2)],
                "findLast": [(1, 2)],
                "findFirstOf": [(1, 2)],
                "findLastOf": [(1, 2)],
                "findFirstNotOf": [(1, 2)],
                "findLastNotOf": [(1, 2)],
            },
            "array": {
                "size": [(0, 0)],
                "length": [(0, 0)],
                "isEmpty": [(0, 0)],
                "insertLast": [(1, 1)],
                "removeAt": [(1, 1)],
                "erase": [(1, 1)],
                "removeLast": [(0, 0)],
                "resize": [(1, 1)],
            },
        }
        for cname, methods in api_classes.items():
            bucket = allowed_m.setdefault(cname, {})
            for mname, arities in methods.items():
                if cname == "string" and mname in ("MakeLower", "MakeUpper"):
                    continue  # Explicitly disallowed
                bucket.setdefault(mname, []).extend(arities)

        return allowed_g, allowed_m

    global_types: Dict[str, str] = {g.name: g.type_name for g in program.globals}
    func_ret_types: Dict[str, str] = {f.name: f.return_type for f in program.functions}
    func_ret_types.update({
        "formatInt": "string",
        "formatUInt": "string",
        "HostGetContentHTTP": "string",
        "HostGetStatusHTTP": "int",
        "HostOpenHTTP": "uintptr",
    })

    def infer_type(expr: Any, env: Dict[str, str]) -> Optional[str]:
        if isinstance(expr, LiteralExpr):
            return expr.kind
        if isinstance(expr, IdentExpr):
            return env.get(expr.name) or global_types.get(expr.name)
        if isinstance(expr, CallExpr):
            return func_ret_types.get(expr.callee)
        if isinstance(expr, IndexExpr):
            base_t = infer_type(expr.target, env)
            if base_t == "JsonValue":
                return "JsonValue"
            if base_t and base_t.startswith("array<") and base_t.endswith(">"):
                return base_t[6:-1]
        if isinstance(expr, MethodCallExpr):
            rt = infer_type(expr.receiver, env)
            if rt == "string":
                if expr.method in ("substr", "Left", "Right", "Trim", "TrimLeft", "TrimRight"):
                    return "string"
                if expr.method in ("find", "findFirst", "findLast", "length", "replace"):
                    return "int"
                if expr.method in ("empty", "isEmpty"):
                    return "bool"
            if rt == "JsonValue":
                if expr.method == "asString":
                    return "string"
                if expr.method in ("asInt", "size"):
                    return "int"
                if expr.method == "getKeys":
                    return "array<string>"
        if isinstance(expr, BinaryExpr) and expr.op == "+":
            lt = infer_type(expr.left, env)
            if lt == "string":
                return "string"
        if isinstance(expr, TernaryExpr):
            return infer_type(expr.then_expr, env) or infer_type(expr.else_expr, env)
        return None

    def validate_calls_against(
        allowed_globals: Dict[str, List[Tuple[int, int]]],
        allowed_methods: Dict[str, Dict[str, List[Tuple[int, int]]]],
    ) -> Tuple[int, int, List[str]]:
        errs: List[str] = []
        calls_cnt = 0
        methods_cnt = 0

        def check_stmt_calls(node: Any, env: Dict[str, str]) -> None:
            nonlocal calls_cnt, methods_cnt
            if node is None:
                return
            if isinstance(node, BlockStmt):
                sub_env = dict(env)
                for s in node.stmts:
                    check_stmt_calls(s, sub_env)
                return
            if isinstance(node, VarDeclStmt):
                for it in node.items:
                    check_stmt_calls(it.init_expr, env)
                    env[it.name] = node.type_name
                return
            if isinstance(node, ForStmt):
                sub_env = dict(env)
                check_stmt_calls(node.init, sub_env)
                check_stmt_calls(node.cond, sub_env)
                check_stmt_calls(node.update, sub_env)
                check_stmt_calls(node.body, sub_env)
                return
            if isinstance(node, IfStmt):
                check_stmt_calls(node.cond, env)
                check_stmt_calls(node.then_branch, dict(env))
                check_stmt_calls(node.else_branch, dict(env))
                return
            if isinstance(node, WhileStmt):
                check_stmt_calls(node.cond, env)
                check_stmt_calls(node.body, dict(env))
                return
            if isinstance(node, ReturnStmt):
                check_stmt_calls(node.expr, env)
                return
            if isinstance(node, ExprStmt):
                check_stmt_calls(node.expr, env)
                return
            if isinstance(node, CallExpr):
                calls_cnt += 1
                for a in node.args:
                    check_stmt_calls(a, env)
                if node.callee not in allowed_globals:
                    errs.append(f"L{node.line}: unknown function '{node.callee}'")
                else:
                    argc = len(node.args)
                    if not any(lo <= argc <= hi for lo, hi in allowed_globals[node.callee]):
                        errs.append(
                            f"L{node.line}: '{node.callee}' called with {argc} args, allowed {allowed_globals[node.callee]}"
                        )
                return
            if isinstance(node, MethodCallExpr):
                methods_cnt += 1
                check_stmt_calls(node.receiver, env)
                for a in node.args:
                    check_stmt_calls(a, env)
                rtype = infer_type(node.receiver, env)
                if rtype and rtype.startswith("array<"):
                    rtype = "array"
                if rtype is None or rtype not in allowed_methods:
                    errs.append(f"L{node.line}: cannot resolve receiver type ({rtype}) for '.{node.method}()'")
                elif node.method not in allowed_methods[rtype]:
                    errs.append(f"L{node.line}: unknown method '{rtype}.{node.method}()'")
                else:
                    argc = len(node.args)
                    if not any(lo <= argc <= hi for lo, hi in allowed_methods[rtype][node.method]):
                        errs.append(
                            f"L{node.line}: '{rtype}.{node.method}' called with {argc} args, allowed {allowed_methods[rtype][node.method]}"
                        )
                return
            if isinstance(node, (UnaryExpr, PostfixExpr)):
                check_stmt_calls(node.operand, env)
            elif isinstance(node, BinaryExpr):
                check_stmt_calls(node.left, env)
                check_stmt_calls(node.right, env)
            elif isinstance(node, TernaryExpr):
                check_stmt_calls(node.cond, env)
                check_stmt_calls(node.then_expr, env)
                check_stmt_calls(node.else_expr, env)
            elif isinstance(node, AssignExpr):
                check_stmt_calls(node.target, env)
                check_stmt_calls(node.value, env)
            elif isinstance(node, IndexExpr):
                check_stmt_calls(node.target, env)
                check_stmt_calls(node.index, env)
            elif isinstance(node, ArrayInitExpr):
                for e in node.elements:
                    check_stmt_calls(e, env)

        for f in program.functions:
            env = {p.name: p.type_name for p in f.params}
            check_stmt_calls(f.body, env)

        return calls_cnt, methods_cnt, errs

    emb_globals, emb_methods = build_allowlists(
        EMBEDDED_POTPLAYER_HOST_GLOBALS, EMBEDDED_POTPLAYER_CLASS_METHODS
    )
    checked_calls, checked_methods, api_errors = validate_calls_against(emb_globals, emb_methods)
    suite.check(
        "PartA-API",
        f"All {checked_calls} function calls and {checked_methods} method calls allowlisted with exact arity (embedded api.txt)",
        len(api_errors) == 0,
        "; ".join(api_errors[:8]),
    )

    if API_TXT.is_file():
        live_host_globals, live_api_classes = parse_potplayer_api_txt(API_TXT)
        drift: List[str] = []
        for fname, arities in EMBEDDED_POTPLAYER_HOST_GLOBALS.items():
            if fname not in live_host_globals:
                drift.append(f"missing global {fname} in live api.txt")
            elif live_host_globals[fname] != arities:
                drift.append(f"global {fname} arity mismatch: embedded={arities}, live={live_host_globals[fname]}")
        for cname, methods in EMBEDDED_POTPLAYER_CLASS_METHODS.items():
            if cname not in live_api_classes:
                drift.append(f"missing class {cname} in live api.txt")
                continue
            for mname, arities in methods.items():
                if mname not in live_api_classes[cname]:
                    drift.append(f"missing method {cname}.{mname} in live api.txt")
                elif live_api_classes[cname][mname] != arities:
                    drift.append(f"method {cname}.{mname} arity mismatch: embedded={arities}, live={live_api_classes[cname][mname]}")
        suite.check(
            "PartA-API-Live",
            "Embedded api.txt allowlist matches local PotPlayer api.txt",
            len(drift) == 0,
            "; ".join(drift[:8]),
        )
        live_globals, live_methods = build_allowlists(live_host_globals, live_api_classes)
        live_calls, live_methods_cnt, live_errors = validate_calls_against(live_globals, live_methods)
        suite.check(
            "PartA-API-Live",
            f"All {live_calls} function calls and {live_methods_cnt} method calls allowlisted with exact arity (live api.txt)",
            len(live_errors) == 0,
            "; ".join(live_errors[:8]),
        )

    # PR #1/#2/#3 invariants
    g_map = {g.name: g for g in program.globals}
    allow_custom = g_map.get("AllowCustomEndpointHost")
    suite.check(
        "PartA-Invariants",
        "AllowCustomEndpointHost = false",
        allow_custom is not None and isinstance(allow_custom.init_expr, LiteralExpr) and allow_custom.init_expr.value is False,
        "AllowCustomEndpointHost must default to false",
    )

    # HostOpenHTTP(..., true) NoCookie
    open_http_calls: List[CallExpr] = []
    walk_ast(program, lambda nd: open_http_calls.append(nd) if isinstance(nd, CallExpr) and nd.callee == "HostOpenHTTP" else None)
    suite.check(
        "PartA-Invariants",
        "HostOpenHTTP(..., true) sets NoCookie=true",
        len(open_http_calls) > 0 and all(
            len(c.args) == 5 and isinstance(c.args[4], LiteralExpr) and c.args[4].value is True
            for c in open_http_calls
        ),
        f"HostOpenHTTP calls: {[len(c.args) for c in open_http_calls]}",
    )

    # HostCloseHTTP(http) before Reader.parse / TryParseSseResponse in SendTranslationRequest
    send_fn = func_map.get("SendTranslationRequest")
    close_lines: List[int] = []
    parse_lines: List[int] = []
    if send_fn:
        def find_order(nd: Any) -> None:
            if isinstance(nd, CallExpr) and nd.callee == "HostCloseHTTP":
                close_lines.append(nd.line)
            if isinstance(nd, CallExpr) and nd.callee == "TryParseSseResponse":
                parse_lines.append(nd.line)
            if isinstance(nd, MethodCallExpr) and nd.method == "parse":
                parse_lines.append(nd.line)

        walk_ast(send_fn.body, find_order)
    suite.check(
        "PartA-Invariants",
        "HostCloseHTTP(http) called before Reader.parse / TryParseSseResponse",
        bool(close_lines) and bool(parse_lines) and max(close_lines) < min(parse_lines),
        f"close_lines={close_lines}, parse_lines={parse_lines}",
    )

    # OnFinalize() calls ServerLogout()
    on_fin = func_map.get("OnFinalize")
    fin_calls: List[str] = []
    if on_fin:
        walk_ast(on_fin.body, lambda nd: fin_calls.append(nd.callee) if isinstance(nd, CallExpr) else None)
    suite.check("PartA-Invariants", "OnFinalize() calls ServerLogout()", "ServerLogout" in fin_calls, f"calls={fin_calls}")

    # R6.2 Defect #6: extractErrorObjectMessage must check code.isUInt() before code.isInt64()
    eem_decl_match = re.search(r"\bstring\s+extractErrorObjectMessage\b", as_source)
    eem_start = eem_decl_match.start() if eem_decl_match else -1
    eem_src = ""
    if eem_start >= 0:
        eem_brace = as_source.find("{", eem_start)
        if eem_brace >= 0:
            depth = 0
            eem_end = -1
            for pos in range(eem_brace, len(as_source)):
                ch = as_source[pos]
                if ch == "{":
                    depth += 1
                elif ch == "}":
                    depth -= 1
                    if depth == 0:
                        eem_end = pos + 1
                        break
            if eem_end > 0:
                eem_src = as_source[eem_start:eem_end]
    eem_uint_match = re.search(r"\bcode\s*\.\s*isUInt\s*\(\s*\)", eem_src)
    eem_int64_match = re.search(r"\bcode\s*\.\s*isInt64\s*\(\s*\)", eem_src)
    suite.check(
        "PartA-Invariants",
        "extractErrorObjectMessage checks code.isUInt() before code.isInt64()",
        eem_start >= 0
        and eem_uint_match is not None
        and eem_int64_match is not None
        and eem_uint_match.start() < eem_int64_match.start(),
        f"eem_start={eem_start}, isUInt_pos={eem_uint_match.start() if eem_uint_match else -1}, "
        f"isInt64_pos={eem_int64_match.start() if eem_int64_match else -1}",
    )

    # StripUtf8Bom & IsNonVisibleContentPartType present and used
    strip_called = False
    nonvis_called = False
    def check_helpers(nd: Any) -> None:
        nonlocal strip_called, nonvis_called
        if isinstance(nd, CallExpr) and nd.callee == "StripUtf8Bom":
            strip_called = True
        if isinstance(nd, CallExpr) and nd.callee == "IsNonVisibleContentPartType":
            nonvis_called = True

    walk_ast(program, check_helpers)
    suite.check("PartA-Invariants", "StripUtf8Bom defined and called", "StripUtf8Bom" in func_map and strip_called, "missing or unused")
    suite.check("PartA-Invariants", "IsNonVisibleContentPartType defined and called", "IsNonVisibleContentPartType" in func_map and nonvis_called, "missing or unused")

    # Static check B4: every DebugReturn path in Translate sets SrcLang="UTF8" and DstLang="UTF8"
    translate_fn = func_map.get("Translate")
    debug_fn = func_map.get("DebugReturn")
    b4_issues: List[str] = []

    def fn_sets_utf8_langs(fn: Optional[FuncDecl]) -> bool:
        if fn is None:
            return False
        assigns: List[Tuple[str, Any]] = []
        def collect(nd: Any) -> None:
            if isinstance(nd, AssignExpr) and nd.op == "=" and isinstance(nd.target, IdentExpr):
                if isinstance(nd.value, LiteralExpr) and nd.value.kind == "string":
                    assigns.append((nd.target.name, nd.value.value))
        walk_ast(fn.body, collect)
        out_params = {p.name for p in fn.params if p.ref_mode in ("out", "inout")}
        utf8_assigned = {name for name, val in assigns if val == b"UTF8"}
        return len(out_params & utf8_assigned) >= 2

    def stmt_sets_utf8(stmt: Any) -> Tuple[bool, bool]:
        has_src = False
        has_dst = False
        def scan(nd: Any) -> None:
            nonlocal has_src, has_dst
            if isinstance(nd, AssignExpr) and nd.op == "=" and isinstance(nd.target, IdentExpr):
                if isinstance(nd.value, LiteralExpr) and nd.value.kind == "string" and nd.value.value == b"UTF8":
                    if nd.target.name == "SrcLang":
                        has_src = True
                    elif nd.target.name == "DstLang":
                        has_dst = True
        walk_ast(stmt, scan)
        return has_src, has_dst

    def expr_has_debug_return(expr: Any) -> bool:
        found = False
        def scan(nd: Any) -> None:
            nonlocal found
            if isinstance(nd, CallExpr) and nd.callee == "DebugReturn":
                found = True
        walk_ast(expr, scan)
        return found

    if translate_fn is None:
        b4_issues.append("Translate function not found")
    else:
        helper_handles_utf8 = fn_sets_utf8_langs(debug_fn)

        def inspect_block_b4(stmts: List[Any], trailing_stmts: List[Any]) -> None:
            for idx, st in enumerate(stmts):
                after = stmts[idx + 1:] + trailing_stmts
                if isinstance(st, ReturnStmt) and expr_has_debug_return(st.expr):
                    if not helper_handles_utf8:
                        src_ok = dst_ok = False
                        for prev in stmts[:idx]:
                            s, d = stmt_sets_utf8(prev)
                            src_ok = src_ok or s
                            dst_ok = dst_ok or d
                        if not (src_ok and dst_ok):
                            b4_issues.append(f"L{st.line}: return DebugReturn(...) without setting SrcLang/DstLang='UTF8'")
                elif isinstance(st, ExprStmt) and isinstance(st.expr, AssignExpr) and expr_has_debug_return(st.expr.value):
                    if not helper_handles_utf8:
                        src_ok = dst_ok = False
                        for sib in after:
                            s, d = stmt_sets_utf8(sib)
                            src_ok = src_ok or s
                            dst_ok = dst_ok or d
                        if not (src_ok and dst_ok):
                            b4_issues.append(f"L{st.line}: assignment from DebugReturn(...) without setting SrcLang/DstLang='UTF8'")
                elif isinstance(st, VarDeclStmt):
                    for it in st.items:
                        if expr_has_debug_return(it.init_expr) and not helper_handles_utf8:
                            src_ok = dst_ok = False
                            for sib in after:
                                s, d = stmt_sets_utf8(sib)
                                src_ok = src_ok or s
                                dst_ok = dst_ok or d
                            if not (src_ok and dst_ok):
                                b4_issues.append(f"L{st.line}: var decl from DebugReturn(...) without setting SrcLang/DstLang='UTF8'")
                elif isinstance(st, BlockStmt):
                    inspect_block_b4(st.stmts, after)
                elif isinstance(st, IfStmt):
                    inspect_block_b4(st.then_branch.stmts if isinstance(st.then_branch, BlockStmt) else [st.then_branch], after)
                    if st.else_branch is not None:
                        inspect_block_b4(st.else_branch.stmts if isinstance(st.else_branch, BlockStmt) else [st.else_branch], after)
                elif isinstance(st, (WhileStmt, ForStmt)):
                    inspect_block_b4(st.body.stmts if isinstance(st.body, BlockStmt) else [st.body], after)

        inspect_block_b4(translate_fn.body.stmts, [])

    suite.check(
        "PartA-B4",
        "Every DebugReturn path in Translate sets SrcLang='UTF8' and DstLang='UTF8'",
        len(b4_issues) == 0,
        "; ".join(b4_issues),
    )

    return program, as_source


# ============================================================================
# Part B: Source-Faithful Behavioral Tests
# ============================================================================

def make_chat_json(content: str) -> str:
    return json.dumps({"choices": [{"message": {"content": content}}]})


def run_translate(
    vm: ASInterpreter,
    text: str,
    src_lang: str,
    dst_lang: str,
    responses: Sequence[Tuple[int, Any]],
    *,
    debug_mode: bool = False,
    enable_retry: bool = False,
    max_retries: int = 1,
    api_key: str = "sk-or-v1-testkey12345",
) -> Tuple[str, str, str]:
    vm.reset()
    vm.set_global("api_key", api_key)
    vm.set_global("DebugMode", debug_mode)
    vm.set_global("EnableQualityRetry", enable_retry)
    vm.set_global("MaxQualityRetries", max_retries)
    vm.set_global("EnableSubtitleCache", False)
    vm.set_http_responses(responses)
    src_box = VarBox(ASString(src_lang.encode("utf-8")))
    dst_box = VarBox(ASString(dst_lang.encode("utf-8")))
    out = vm.call_func("Translate", text, src_box, dst_box)
    return out, src_box.val.to_str(), dst_box.val.to_str()


def run_part_b(suite: Suite, program: Program) -> None:
    vm = ASInterpreter(program)

    # ------------------------------------------------------------------
    # A1: Secret Redaction
    # ------------------------------------------------------------------
    a1_cases: List[Tuple[str, str, List[str]]] = [
        (
            "A1: Authorization Token token=...",
            'Authorization: Token token="abc123secret"',
            ["abc123secret"],
        ),
        (
            "A1: Authorization Digest username/response",
            'Authorization: Digest username="admin", realm="api", response="9f86d081884c7d659a2feaa0c55ad015"',
            ["admin", "9f86d081884c7d659a2feaa0c55ad015"],
        ),
        (
            "A1: Nested escaped JSON x-api-key",
            r'{"error":{"message":"Rejected {\"x-api-key\": \"prov_secret_999\"}"}}',
            ["prov_secret_999"],
        ),
        (
            "A1: Escaped quote value x-api-key",
            r'"x-api-key": \"prov_secret_999\"',
            ["prov_secret_999"],
        ),
        (
            "A1: Escaped quote value authorization Basic",
            r'"authorization": \"Basic dXNlcjpwYXNz\"',
            ["dXNlcjpwYXNz"],
        ),
        (
            "A1: JSON whitespace before colon x-api-key",
            '{"x-api-key" : "prov_secret_123"}',
            ["prov_secret_123"],
        ),
        (
            "A1: JSON whitespace before colon authorization",
            '{"authorization" : "Basic dXNlcjpwYXNz"}',
            ["dXNlcjpwYXNz"],
        ),
        (
            "A1: Spaced equals api_key = ...",
            'api_key = "prov_secret_123"',
            ["prov_secret_123"],
        ),
        (
            "A1: Spaced colon Authorization : Basic ...",
            "Authorization : Basic dXNlcjpwYXNz",
            ["dXNlcjpwYXNz"],
        ),
        (
            "A1: URL userinfo with semicolon in password",
            "https://user:p;ass@proxy.internal:8443/api",
            ["p;ass", "user:"],
        ),
        (
            "A1: URL userinfo with ampersand in password",
            "https://user:a&b@proxy.internal/api",
            ["a&b", "user:"],
        ),
        # PR #1 regressions
        (
            "A1-PR1: active api_key exact and case-folded",
            "Failed with MY_SECRET_KEY_ABC and my_secret_key_abc",
            ["MY_SECRET_KEY_ABC", "my_secret_key_abc"],
        ),
        (
            "A1-PR1: sk-or-v1 token",
            "Invalid key sk-or-v1-deadbeef1234567890",
            ["sk-or-v1-deadbeef1234567890"],
        ),
        (
            "A1-PR1: Bearer token",
            "Header Bearer eyJhbGciOiJIUzI1NiJ9.secret",
            ["eyJhbGciOiJIUzI1NiJ9.secret"],
        ),
        (
            "A1-PR1: Proxy-Authorization Basic",
            "Proxy-Authorization: Basic dXNlcjpzZWNyZXQ=",
            ["dXNlcjpzZWNyZXQ="],
        ),
        (
            "A1-PR1: URL query ?api_key=...&token=...",
            "https://api.example.com/v1?api_key=qsecret1&token=qsecret2",
            ["qsecret1", "qsecret2"],
        ),
        # Adversarial review regressions: base64 padding, multi-escaped Digest, standalone Bearer token=...
        (
            "A1-Adv: JSON Authorization Basic with == padding",
            '{"Authorization": "Basic dXNlcjpwYXNz=="}',
            ["dXNlcjpwYXNz==", "dXNlcjpwYXNz"],
        ),
        (
            "A1-Adv: Escaped JSON Proxy-Authorization Basic with = padding",
            r'{\"Proxy-Authorization\": \"Basic YWI=\"}',
            ["YWI="],
        ),
        (
            "A1-Adv: Header Authorization Basic quoted with == padding",
            'Authorization: Basic "dXNlcjpwYXNz=="',
            ["dXNlcjpwYXNz==", "dXNlcjpwYXNz"],
        ),
        (
            "A1-Adv: JSON Authorization Token with = padding",
            '{"Authorization": "Token abcdef="}',
            ["abcdef="],
        ),
        (
            "A1-Adv: JSON Authorization ApiKey with == padding",
            '{"Authorization": "ApiKey abcdef=="}',
            ["abcdef=="],
        ),
        (
            "A1-Adv: Double/triple-escaped JSON Digest auth header",
            r'{\"Authorization\": \"Digest username=\\\"alice\\\", response=\\\"deadbeef\\\"\"}',
            ["alice", "deadbeef"],
        ),
        (
            "A1-Adv: Standalone Bearer token=\"mysecret123\"",
            'Invalid header: Bearer token="mysecret123"',
            ["mysecret123"],
        ),
        (
            "A1-Delta: JSON Authorization Token token=\"abc123secret\"",
            r'{"Authorization": "Token token=\"abc123secret\""}',
            ["abc123secret"],
        ),
    ]

    for label, inp, forbidden in a1_cases:
        vm.reset()
        vm.set_global("api_key", "MY_SECRET_KEY_ABC")
        out = vm.call_func("RedactSecrets", inp)
        leaked = [s for s in forbidden if s in out]
        suite.check("A1-Redaction", label, len(leaked) == 0, f"leaked={leaked}, out={out!r}")
        out2 = vm.call_func("RedactSecrets", out)
        suite.eq("A1-Idempotency", f"Idempotent: {label}", out2, out)

    # Delta fix regressions: quoted auth header preserving trailing context + idempotency
    a1_delta_preserve: List[Tuple[str, str, List[str], List[str]]] = [
        (
            "A1-Delta: Quoted Authorization Basic preserves trailing 'from upstream'",
            'Failed header "Authorization: Basic dXNlcjpwYXM=" from upstream',
            ["dXNlcjpwYXM="],
            ["from upstream"],
        ),
        (
            "A1-Delta: err=\"Authorization: Basic ...\" preserves 'status=401'",
            'err="Authorization: Basic dXNlcjpwYXM=" status=401',
            ["dXNlcjpwYXM="],
            ["status=401"],
        ),
        (
            "A1-Delta: err=\"Authorization: Token ...\" preserves 'status=401'",
            'err="Authorization: Token dXNlcjpwYXM=" status=401',
            ["dXNlcjpwYXM="],
            ["status=401"],
        ),
    ]
    for label, inp, forbidden, must_keep in a1_delta_preserve:
        vm.reset()
        vm.set_global("api_key", "MY_SECRET_KEY_ABC")
        out = vm.call_func("RedactSecrets", inp)
        leaked = [s for s in forbidden if s in out]
        missing = [s for s in must_keep if s not in out]
        suite.check(
            "A1-Redaction-Delta",
            label,
            len(leaked) == 0 and len(missing) == 0,
            f"leaked={leaked}, missing={missing}, out={out!r}",
        )
        out2 = vm.call_func("RedactSecrets", out)
        suite.eq("A1-Idempotency", f"Idempotent: {label}", out2, out)

    for label, prose in [
        ("A1-Prose: Invalid token: expired", "Invalid token: expired"),
        ("A1-Prose: password: must be 8 chars", "password: must be 8 chars"),
    ]:
        vm.reset()
        out = vm.call_func("RedactSecrets", prose)
        suite.eq("A1-Prose", label, out, prose)

    # ------------------------------------------------------------------
    # A2: ASCII Headers / Endpoint / API Key
    # ------------------------------------------------------------------
    vm.reset()
    suite.eq("A2-ASCII", "SanitizeHeaderValue rejects non-ASCII Korean", vm.call_func("SanitizeHeaderValue", "PotPlayer 자막 번역"), "")
    suite.eq("A2-ASCII", "SanitizeApiKey rejects NBSP \\u00A0", vm.call_func("SanitizeApiKey", "sk-or-v1-abc123\u00A0"), "")
    suite.eq("A2-ASCII", "SanitizeApiKey rejects ZWSP \\u200B", vm.call_func("SanitizeApiKey", "sk-or-v1-abc123\u200B"), "")
    suite.eq("A2-ASCII", "SanitizeRefererHeader rejects fragment #section", vm.call_func("SanitizeRefererHeader", "https://example.com/app#section"), "")
    suite.eq("A2-ASCII", "NormalizeAndValidateEndpoint rejects NBSP \\u00A0", vm.call_func("NormalizeAndValidateEndpoint", "https://openrouter.ai/api/v1/chat/completions\u00A0"), "")
    suite.eq("A2-ASCII", "SanitizeHeaderValue accepts ASCII", vm.call_func("SanitizeHeaderValue", "PotPlayer OpenRouter Translate"), "PotPlayer OpenRouter Translate")
    suite.eq("A2-ASCII", "SanitizeRefererHeader accepts valid URL", vm.call_func("SanitizeRefererHeader", "https://github.com/owner/repo"), "https://github.com/owner/repo")
    suite.eq(
        "A2-ASCII",
        "NormalizeAndValidateEndpoint accepts valid openrouter URL",
        vm.call_func("NormalizeAndValidateEndpoint", "https://openrouter.ai/api/v1/chat/completions"),
        "https://openrouter.ai/api/v1/chat/completions",
    )

    # ------------------------------------------------------------------
    # A3: top_p exclusive min & JSON escaping regressions
    # ------------------------------------------------------------------
    for top_p_in, expected_top_p in [("0", 0.9), ("0.0", 0.9), ("0.01", 0.01), ("1.0", 1.0)]:
        vm.reset()
        vm.set_global("RequestTopP", top_p_in)
        body = vm.call_func("BuildPostBody", "sys", "hello")
        parsed = json.loads(body)
        suite.eq("A3-TopP", f"BuildPostBody RequestTopP={top_p_in!r}", parsed.get("top_p"), expected_top_p)

    # PR #1 JSON escaping regressions
    vm.reset()
    vm.set_global("RequestTemperature", '0.2,"provider":{}')
    ctrl_text = "".join(chr(c) for c in range(0x00, 0x20)) + '"\\end'
    body = vm.call_func("BuildPostBody", "sys", ctrl_text)
    try:
        parsed = json.loads(body)
        ok_ctrl = (
            parsed["messages"][1]["content"] == ctrl_text
            and "provider" not in parsed
            and parsed["temperature"] == 0.2
        )
        suite.check("A3-PR1-Json", "JSON escapes 0x00..0x1F, quotes, backslashes, numeric injection", ok_ctrl, f"parsed={parsed!r}")
    except Exception as e:
        suite.check("A3-PR1-Json", "JSON escapes 0x00..0x1F, quotes, backslashes, numeric injection", False, f"invalid JSON: {e}")

    # ------------------------------------------------------------------
    # A4: ServerLogin reset on failure
    # ------------------------------------------------------------------
    vm.reset()
    login_res = vm.call_func("ServerLogin", "openai/gpt-4o", "bad key")
    suite.eq("A4-Login", "ServerLogin returns 'fail' on bad key", login_res, "fail")
    suite.eq("A4-Login", "ServerLogin clears runtime_model on failure", vm.get_global("runtime_model"), "")

    # ------------------------------------------------------------------
    # B1: SSE Parsing
    # ------------------------------------------------------------------
    def call_sse(body: str, is_http_err: bool = False, status: int = 200) -> Tuple[bool, str, str]:
        vm.reset()
        c_box = VarBox(ASString(b""))
        e_box = VarBox(ASString(b""))
        ok = vm.call_func("TryParseSseResponse", body, is_http_err, status, c_box, e_box)
        return bool(ok), c_box.val.to_str(), e_box.val.to_str()

    ok, content, err = call_sse('data: {"choices":[\ndata: {"delta":{"content":"Bonjour"}}\ndata: ]}\n\ndata: [DONE]\n')
    suite.check("B1-SSE", "Multi-line data: event reassembled", ok and content == "Bonjour" and err == "", f"ok={ok}, content={content!r}, err={err!r}")

    ok, content, err = call_sse('<html><script>\nvar cfg = {\n  data: {"message": "maintenance"}\n};\n</script></html>')
    suite.check("B1-SSE", "Indented HTML/JS data: rejected (returns False)", not ok, f"ok={ok}, content={content!r}, err={err!r}")

    delta_plus_summary = (
        'data: {"choices":[{"delta":{"content":"Hello "}}]}\n\n'
        'data: {"choices":[{"delta":{"content":"world"}}]}\n\n'
        'data: {"choices":[{"message":{"content":"Hello world"}}]}\n\n'
        'data: [DONE]\n\n'
    )
    ok, content, err = call_sse(delta_plus_summary)
    suite.check("B1-SSE", "Delta chunks followed by summary message not duplicated", ok and content == "Hello world" and err == "", f"ok={ok}, content={content!r}, err={err!r}")

    ok, content, err = call_sse("event: error\ndata: Upstream provider timed out sk-or-v1-secret\n\n")
    suite.check(
        "B1-SSE",
        "event: error non-JSON payload extracted and redacted",
        ok and ("Upstream provider timed out" in err) and ("sk-or-v1-secret" not in err),
        f"ok={ok}, content={content!r}, err={err!r}",
    )

    ok, content, err = call_sse(": OPENROUTER PROCESSING\n\ndata: [DONE]\n\n")
    suite.check(
        "B1-SSE",
        "SSE keepalive + [DONE] only returns True with empty-content error",
        ok and err == "No translation content in response.",
        f"ok={ok}, content={content!r}, err={err!r}",
    )

    ok, content, err = call_sse(
        'data: {"choices":[{"delta":{"content":"Hi "}}]}\ndata: {"choices":[{"delta":{"content":"there"}}]}\ndata: [DONE]\n'
    )
    suite.check("B1-SSE", "Single-line data: events without blank lines concatenate", ok and content == "Hi there" and err == "", f"ok={ok}, content={content!r}, err={err!r}")

    # Adversarial review regressions: SSE event: error with JSON without error key + no blank line
    ok, content, err = call_sse(
        'data: {"choices":[{"delta":{"content":"Partial"}}]}\n\nevent: error\ndata: {"reason":"upstream_overloaded"}\n\n'
    )
    suite.check(
        "B1-SSE-Adv",
        "event: error JSON without error key clears content and returns payload",
        ok and content == "" and ("upstream_overloaded" in err),
        f"ok={ok}, content={content!r}, err={err!r}",
    )

    ok, content, err = call_sse(
        'data: {"choices":[{"delta":{"content":"Partial"}}]}\nevent: error\ndata: stream aborted\n'
    )
    suite.check(
        "B1-SSE-Adv",
        "event: error without blank line clears content and returns error",
        ok and content == "" and ("stream aborted" in err),
        f"ok={ok}, content={content!r}, err={err!r}",
    )

    # ------------------------------------------------------------------
    # B2: detail error extraction & PR #3 regressions
    # ------------------------------------------------------------------
    vm.reset()
    j1 = ASJsonValue({"detail": [{"type": "missing", "loc": ["body", "messages"], "msg": "Field required"}]})
    suite.eq("B2-Detail", "detail array with msg extracted", vm.call_func("getErrorMessage", j1), "Field required")

    j2 = ASJsonValue({"detail": {"message": "Model not found", "code": 404}})
    suite.eq("B2-Detail", "detail object with message extracted", vm.call_func("getErrorMessage", j2), "Model not found")

    # PR #3 regressions
    j3 = ASJsonValue({"error": {"type": "rate_limit_exceeded"}})
    suite.eq("B2-PR3", "error.type fallback", vm.call_func("getErrorMessage", j3), "rate_limit_exceeded")

    j4 = ASJsonValue({"choices": [], "message": "should report message when choices empty"})
    suite.eq("B2-PR3", "empty choices falls back to top-level message", vm.call_func("getErrorMessage", j4), "should report message when choices empty")

    j5 = ASJsonValue({"choices": [{"message": {"content": "ok"}}], "message": "not an error"})
    suite.eq("B2-PR3", "non-empty choices does not scrape top-level message", vm.call_func("getErrorMessage", j5), "")

    j6 = ASJsonValue({
        "choices": [{
            "message": {
                "content": [
                    {"type": "reasoning", "text": "hidden1"},
                    {"type": "thinking", "text": "hidden2"},
                    {"type": "thought", "text": "hidden3"},
                    {"type": "summary", "text": "hidden4"},
                    {"type": "summary_text", "text": "hidden5"},
                    {"type": "refusal", "text": "hidden6"},
                    {"type": "text", "text": "Visible answer"},
                ]
            }
        }]
    })
    suite.eq("B2-PR3", "Non-visible content part types filtered", vm.call_func("getChoiceContent", j6), "Visible answer")

    # ------------------------------------------------------------------
    # B3: Empty HTTP body
    # ------------------------------------------------------------------
    vm.reset()
    vm.set_global("api_key", "sk-or-v1-test12345")
    vm.set_http_responses([(0, "")])
    hdr = vm.call_func("BuildSendHeader")
    res = vm.call_func("SendTranslationRequest", "https://openrouter.ai/api/v1/chat/completions", hdr, "sys", "hi")
    err_b3_0 = vm.get_global("last_error")
    suite.check(
        "B3-EmptyBody",
        "status=0 empty body reports empty/timeout/connection error (not JSON parse error)",
        res == "" and err_b3_0 != "Could not parse JSON response." and any(w in err_b3_0.lower() for w in ("empty", "timed out", "timeout", "connection")),
        f"res={res!r}, last_error={err_b3_0!r}",
    )

    vm.reset()
    vm.set_global("api_key", "sk-or-v1-test12345")
    vm.set_http_responses([(204, "")])
    hdr = vm.call_func("BuildSendHeader")
    res = vm.call_func("SendTranslationRequest", "https://openrouter.ai/api/v1/chat/completions", hdr, "sys", "hi")
    err_b3_204 = vm.get_global("last_error")
    suite.check(
        "B3-EmptyBody",
        "status=204 empty body reports empty/204 error (not JSON parse error)",
        res == "" and err_b3_204 != "Could not parse JSON response." and ("empty" in err_b3_204.lower() or "204" in err_b3_204),
        f"res={res!r}, last_error={err_b3_204!r}",
    )

    vm.reset()
    vm.set_global("api_key", "sk-or-v1-test12345")
    vm.set_http_responses([(0, make_chat_json("Success despite status 0"))])
    hdr = vm.call_func("BuildSendHeader")
    res = vm.call_func("SendTranslationRequest", "https://openrouter.ai/api/v1/chat/completions", hdr, "sys", "hi")
    suite.eq("B3-EmptyBody", "status=0 with valid JSON body still succeeds", res, "Success despite status 0")

    # ------------------------------------------------------------------
    # B4: DebugReturn UTF-8 behavioral check
    # ------------------------------------------------------------------
    out_b4, src_b4, dst_b4 = run_translate(
        vm,
        "Hello",
        "English",
        "Korean",
        [(400, json.dumps({"error": {"message": "잘못된 요청입니다"}}))],
        debug_mode=True,
    )
    suite.check(
        "B4-DebugUTF8",
        "DebugMode non-ASCII error response sets SrcLang='UTF8' and DstLang='UTF8'",
        ("잘못된 요청입니다" in out_b4) and src_b4 == "UTF8" and dst_b4 == "UTF8",
        f"out={out_b4!r}, SrcLang={src_b4!r}, DstLang={dst_b4!r}",
    )

    # Also test early DebugReturn path (missing API key)
    out_b4_early, src_b4_e, dst_b4_e = run_translate(
        vm, "Hello", "English", "Korean", [], debug_mode=True, api_key=""
    )
    suite.check(
        "B4-DebugUTF8",
        "DebugMode early missing-key DebugReturn sets SrcLang='UTF8' and DstLang='UTF8'",
        bool(out_b4_early) and src_b4_e == "UTF8" and dst_b4_e == "UTF8",
        f"out={out_b4_early!r}, SrcLang={src_b4_e!r}, DstLang={dst_b4_e!r}",
    )

    # ------------------------------------------------------------------
    # C1: Conditional URL-Escape Handling
    # ------------------------------------------------------------------
    c1_preserve = [
        ("C1-Preserve: Turkish %25 indirim", "25% discount", "%25 indirim"),
        ("C1-Preserve: Turkish %40 ihtimal", "40% chance", "%40 ihtimal"),
        ("C1-Preserve: Turkish %24 faiz", "24% interest", "%24 faiz"),
        ("C1-Preserve: Turkish %20", "20%", "%20"),
        ("C1-Preserve: Turkish %20 indirim", "20% discount", "%20 indirim"),
        ("C1-Preserve: Printf %2d and %2f", "Use %2d for integers and %2f for floats", "Use %2d for integers and %2f for floats"),
        ("C1-Preserve: URL with %20", "Open https://example.com/my%20file.pdf", "Open https://example.com/my%20file.pdf"),
    ]
    for label, orig, model_out in c1_preserve:
        out, _, _ = run_translate(vm, orig, "English", "Turkish", [(200, make_chat_json(model_out))])
        suite.eq("C1-UrlEscape", label, out, model_out)

    c1_decode = [
        ("C1-Decode: Hello%20world", "Hello world", "Hello%20world", "Hello world"),
        ("C1-Decode: Line1%0ALine2", "Line1\nLine2", "Line1%0ALine2", "Line1\nLine2"),
        ("C1-Decode: Wait%2C%20what%3F", "Wait, what?", "Wait%2C%20what%3F", "Wait, what?"),
        ("C1-Decode: foo%20%2520bar -> foo %20bar", "foo %20bar", "foo%20%2520bar", "foo %20bar"),
    ]
    for label, orig, model_out, expected in c1_decode:
        out, _, _ = run_translate(vm, orig, "Korean", "English", [(200, make_chat_json(model_out))])
        suite.eq("C1-UrlEscape", label, out, expected)

    out_br_esc, _, _ = run_translate(vm, "Line1\nLine2", "Korean", "English", [(200, make_chat_json("Line1<br%20/>Line2"))])
    suite.check(
        "C1-UrlEscape",
        "C1-Decode: <br%20/> decoded (not dropped, no %20 left)",
        out_br_esc in ("Line1\nLine2", "Line1<br />Line2"),
        f"actual={out_br_esc!r}",
    )

    # Adversarial review regression: Turkish dual %20 percentages
    tr_dual_orig = "20% off today, 20% off tomorrow."
    tr_dual_out = "Bugün %20 indirim, yarın %20 indirim."
    vm.reset()
    vm.set_global("EnableQualityRetry", True)
    suite.eq(
        "C1-UrlEscape-Adv",
        "Turkish dual %20: IsLikelyUrlEncodedOutput == False",
        vm.call_func("IsLikelyUrlEncodedOutput", tr_dual_out, tr_dual_orig),
        False,
    )
    suite.eq(
        "C1-UrlEscape-Adv",
        "Turkish dual %20: CleanTranslatedText preserves both %20",
        vm.call_func("CleanTranslatedText", tr_dual_out, "Turkish", tr_dual_orig),
        tr_dual_out,
    )
    suite.eq(
        "C1-UrlEscape-Adv",
        "Turkish dual %20: NeedsQualityRetry == False",
        vm.call_func("NeedsQualityRetry", tr_dual_out, tr_dual_out, [], [], tr_dual_orig, "Turkish"),
        False,
    )
    out_tr_dual, _, _ = run_translate(
        vm, tr_dual_orig, "English", "Turkish", [(200, make_chat_json(tr_dual_out)), (200, make_chat_json("RETRY_CALLED"))], enable_retry=True
    )
    suite.check(
        "C1-UrlEscape-Adv",
        "Turkish dual %20: Translate preserves both %20 with 0 retries",
        out_tr_dual == tr_dual_out and len(vm.http_calls) == 1,
        f"out={out_tr_dual!r}, http_calls={len(vm.http_calls)}",
    )

    # ------------------------------------------------------------------
    # C2: Cross-Language Tag Reordering & Prompt Hygiene
    # ------------------------------------------------------------------
    out_reord1, _, _ = run_translate(
        vm,
        "The <i>big</i> <b>house</b>",
        "English",
        "French",
        [(200, make_chat_json("La __POT_TAG_C__maison__POT_TAG_D__ __POT_TAG_A__grande__POT_TAG_B__"))],
    )
    suite.eq("C2-Tags", "Cross-language tag reordering EN->FR accepted", out_reord1, "La <b>maison</b> <i>grande</i>")

    out_reord2, _, _ = run_translate(
        vm,
        "He gave <i>Alice</i> a <b>book</b>.",
        "English",
        "Korean",
        [(200, make_chat_json("그는 __POT_TAG_C__책__POT_TAG_D__을 __POT_TAG_A__앨리스__POT_TAG_B__에게 주었다."))],
    )
    suite.eq("C2-Tags", "EN->KO SOV tag reordering accepted", out_reord2, "그는 <b>책</b>을 <i>앨리스</i>에게 주었다.")

    out_swapped, _, _ = run_translate(
        vm,
        "<i>hello</i>",
        "English",
        "French",
        [(200, make_chat_json("__POT_TAG_B__bonjour__POT_TAG_A__"))],
    )
    suite.eq("C2-Tags", "Swapped open/close pair (</i>hello<i>) rejected", out_swapped, "")

    out_halluc1, _, _ = run_translate(
        vm,
        "Hello",
        "English",
        "Korean",
        [(200, make_chat_json("__POT_TAG_1__ 안녕"))],
    )
    suite.eq("C2-Tags", "Hallucinated __POT_TAG_1__ rejected", out_halluc1, "")

    out_halluc2, _, _ = run_translate(
        vm,
        "Hello",
        "English",
        "Korean",
        [(200, make_chat_json("__pot_tag_a__ 안녕"))],
    )
    suite.eq("C2-Tags", "Hallucinated lowercase __pot_tag_a__ rejected", out_halluc2, "")

    # Prompt hygiene via captured HTTP request body
    run_translate(vm, "Hello world", "English", "Korean", [(200, make_chat_json("안녕"))])
    sys_plain = json.loads(vm.http_calls[0].post_data)["messages"][0]["content"]
    suite.check(
        "C2-Prompt",
        "System prompt omits __POT_TAG_A__ when no protected tokens",
        "__POT_TAG_A__" not in sys_plain,
        f"systemPrompt contained __POT_TAG_A__: {sys_plain!r}",
    )

    run_translate(vm, "<i>Hello</i>", "English", "Korean", [(200, make_chat_json("__POT_TAG_A__안녕__POT_TAG_B__"))])
    sys_tagged = json.loads(vm.http_calls[0].post_data)["messages"][0]["content"]
    suite.check(
        "C2-Prompt",
        "System prompt includes __POT_TAG_A__ and omits 'or reorder it' when tags present",
        ("__POT_TAG_A__" in sys_tagged) and ("or reorder it" not in sys_tagged.lower()),
        f"systemPrompt={sys_tagged!r}",
    )

    # ------------------------------------------------------------------
    # C3: Symmetric Wrapper Cleaning & English False Positives
    # ------------------------------------------------------------------
    c3_salvage = [
        ("C3-Salvage: fenced code block", "```\n안녕하세요\n```", "안녕하세요"),
        ("C3-Salvage: Translation:", "Translation: 안녕하세요", "안녕하세요"),
        ("C3-Salvage: Translated text:", "Translated text: 안녕하세요", "안녕하세요"),
        ("C3-Salvage: Translated subtitle:", "Translated subtitle: 안녕하세요", "안녕하세요"),
        ("C3-Salvage: Output:", "Output: 안녕하세요", "안녕하세요"),
        ("C3-Salvage: Translation: + fence", "Translation:\n```\n안녕하세요\n```", "안녕하세요"),
        ("C3-Salvage: Here is the translation: + fence", "Here is the translation:\n```\n안녕하세요\n```", "안녕하세요"),
    ]
    for label, model_out, expected in c3_salvage:
        out, _, _ = run_translate(vm, "Hello", "English", "Korean", [(200, make_chat_json(model_out))])
        suite.eq("C3-Cleaning", label, out, expected)

    for br_variant in ("<br>", "<BR>", "<BR/>", "<br />", "<br  />"):
        out, _, _ = run_translate(vm, "A\nB", "English", "Korean", [(200, make_chat_json(f"가{br_variant}나"))])
        suite.eq("C3-BR", f"Normalize {br_variant} to newline", out, "가\n나")

    c3_en_fp = [
        ("C3-EnglishFP: Output: 500 watts", "출력: 500와트", "Output: 500 watts"),
        ("C3-EnglishFP: Translation: Hello", "번역: 안녕", "Translation: Hello"),
        ("C3-EnglishFP: Here's my version: ...", "여기 내 버전이야: 그가 먼저 시작했어.", "Here's my version: he started it."),
    ]
    for label, orig, model_out in c3_en_fp:
        out, _, _ = run_translate(vm, orig, "Korean", "English", [(200, make_chat_json(model_out))])
        suite.eq("C3-EnglishFP", label, out, model_out)

    # ------------------------------------------------------------------
    # C4: Subtitle HTML Allowlist
    # ------------------------------------------------------------------
    def call_protect(text: str) -> Tuple[str, List[str], List[str], bool]:
        vm.reset()
        parts_box = VarBox(ASArray())
        tokens_box = VarBox(ASArray())
        ov_box = VarBox(False)
        req = vm.call_func("ProtectMarkup", text, parts_box, tokens_box, ov_box)
        parts = [x.to_str() for x in parts_box.val.items]
        toks = [x.to_str() for x in tokens_box.val.items]
        return req, parts, toks, bool(ov_box.val)

    for s in ("<laughs>", "<man shouting>", "<in French>", "<sighs deeply> I'm tired.", "if x<y and y>z", "<i think so>"):
        req, parts, _, _ = call_protect(s)
        suite.check("C4-HtmlAllowlist", f"NOT protected: {s!r}", len(parts) == 0 and req == s, f"parts={parts!r}, req={req!r}")

    for tag in ("<i>", "</i>", '<font color="#fff">', "<br />", "<c.yellow>", "<v Alice>", "<lang ko>"):
        req, parts, _, _ = call_protect(f"Hi {tag} there")
        suite.check("C4-HtmlAllowlist", f"Protected: {tag!r}", parts == [tag], f"parts={parts!r}, req={req!r}")

    # ------------------------------------------------------------------
    # C5: ASS Inline Escapes
    # ------------------------------------------------------------------
    _, parts, _, _ = call_protect(r"{\an8}Line one\NLine two")
    suite.eq("C5-AssEscapes", r"Protect {\an8} and \N", parts, [r"{\an8}", r"\N"])

    out_c5_markup, _, _ = run_translate(vm, r"{\an8}\N", "English", "Korean", [(200, make_chat_json("WRONG"))])
    suite.check(
        "C5-AssEscapes",
        r"Markup-only {\an8}\N returns original without API call",
        out_c5_markup == r"{\an8}\N" and len(vm.http_calls) == 0,
        f"out={out_c5_markup!r}, http_calls={len(vm.http_calls)}",
    )

    _, parts, _, _ = call_protect(r"{\pos(100,200)}\h")
    suite.eq("C5-AssEscapes", r"Protect {\pos(100,200)} and \h", parts, [r"{\pos(100,200)}", r"\h"])

    _, parts, _, _ = call_protect(r"Line one\NLine two")
    suite.eq("C5-AssEscapes", r"Protect bare \N", parts, [r"\N"])

    # Adversarial review regressions: ASS \N after colon
    _, parts, _, _ = call_protect(r"{\an8}Warning:\NDo not enter")
    suite.eq("C5-AssEscapes-Adv", r"Protect {\an8} and \N after colon", parts, [r"{\an8}", r"\N"])

    _, parts, _, _ = call_protect(r"Warning:\NDo not enter")
    suite.eq("C5-AssEscapes-Adv", r"Protect bare \N after colon", parts, [r"\N"])

    for win_path in (r"Open C:\NewFolder\notes.txt", r"\\server\New"):
        _, parts, _, _ = call_protect(win_path)
        suite.eq("C5-AssEscapes", f"Windows path NOT protected: {win_path!r}", parts, [])

    # ------------------------------------------------------------------
    # C6: Quality Retry Hygiene
    # ------------------------------------------------------------------
    out_c6_1, _, _ = run_translate(
        vm,
        "Hello",
        "English",
        "Korean",
        [(200, make_chat_json("Here is the translation:\n안녕하세요")), (200, make_chat_json("RETRY_WAS_CALLED"))],
        enable_retry=True,
        max_retries=1,
    )
    suite.check(
        "C6-Retry",
        "Cleaned 'Here is the translation:\\n안녕하세요' -> 0 wasted retries",
        out_c6_1 == "안녕하세요" and len(vm.http_calls) == 1,
        f"out={out_c6_1!r}, http_calls={len(vm.http_calls)}",
    )

    out_c6_2, _, _ = run_translate(
        vm,
        "Hello",
        "English",
        "Korean",
        [(200, make_chat_json("```\n안녕하세요\n```")), (200, make_chat_json("RETRY_WAS_CALLED"))],
        enable_retry=True,
        max_retries=1,
    )
    suite.check(
        "C6-Retry",
        "Cleaned fenced block '```\\n안녕하세요\\n```' -> 0 wasted retries",
        out_c6_2 == "안녕하세요" and len(vm.http_calls) == 1,
        f"out={out_c6_2!r}, http_calls={len(vm.http_calls)}",
    )

    # Retry loop must not overwrite a valid cleaned ret with an invalid retry
    out_c6_3, _, _ = run_translate(
        vm,
        "Hello world",
        "Korean",
        "English",
        [(200, make_chat_json("First%20answer")), (200, make_chat_json("__POT_TAG_1__ invalid"))],
        enable_retry=True,
        max_retries=1,
    )
    suite.eq("C6-Retry", "Valid ret not overwritten by invalid retry", out_c6_3, "First answer")

    # Retry loop must not overwrite a valid cleaned ret with an equally noisy retry
    out_c6_4, _, _ = run_translate(
        vm,
        "Hello world",
        "Korean",
        "English",
        [(200, make_chat_json("First%20answer")), (200, make_chat_json("Second%20answer"))],
        enable_retry=True,
        max_retries=1,
    )
    suite.eq("C6-Retry", "Valid ret not overwritten by equally noisy retry", out_c6_4, "First answer")

    # ------------------------------------------------------------------
    # S1: Thinking / Thought Tag Stripping & Unclosed Block Detection
    # ------------------------------------------------------------------
    s1_strip_cases = [
        ("S1: <thought>...</thought>\\n안녕하세요", "<thought>reasoning</thought>\n안녕하세요", "안녕하세요"),
        ("S1: reasoning\\n</think>\\n안녕하세요", "reasoning\n</think>\n안녕하세요", "안녕하세요"),
        ("S1: reasoning\\n</thought>\\n안녕하세요", "reasoning\n</thought>\n안녕하세요", "안녕하세요"),
    ]
    for label, model_out, expected in s1_strip_cases:
        vm.reset()
        cleaned_s1 = vm.call_func("CleanTranslatedText", model_out, "Korean", "Hello")
        suite.eq("S1-Think", f"CleanTranslatedText: {label}", cleaned_s1, expected)
        out_s1, _, _ = run_translate(vm, "Hello", "English", "Korean", [(200, make_chat_json(model_out))])
        suite.eq("S1-Think", f"Translate: {label}", out_s1, expected)

    vm.reset()
    suite.eq(
        "S1-Think",
        "Unclosed <thought>no end: HasUnclosedThinkBlock == True",
        vm.call_func("HasUnclosedThinkBlock", "<thought>no end"),
        True,
    )
    vm.reset()
    suite.eq(
        "S1-Think",
        "Unclosed <thought>no end: IsInvalidCleanedOutput == True",
        vm.call_func("IsInvalidCleanedOutput", "<thought>no end", [], [], "Hello", "Korean"),
        True,
    )
    out_s1_unclosed, _, _ = run_translate(
        vm, "Hello", "English", "Korean", [(200, make_chat_json("<thought>no end"))]
    )
    suite.eq("S1-Think", "Unclosed <thought>no end: Translate rejects output", out_s1_unclosed, "")

    # ------------------------------------------------------------------
    # S2: Single-Quoted Attributes & Apostrophes Inside Subtitle Tags
    # ------------------------------------------------------------------
    req_s2_1, parts_s2_1, toks_s2_1, _ = call_protect("<v O'Brien>Hello</v>")
    suite.check(
        "S2-TagQuotes",
        "<v O'Brien>Hello</v> protects tags cleanly leaving 'Hello'",
        parts_s2_1 == ["<v O'Brien>", "</v>"] and len(toks_s2_1) == 2 and req_s2_1 == f"{toks_s2_1[0]}Hello{toks_s2_1[1]}",
        f"parts={parts_s2_1!r}, req={req_s2_1!r}",
    )

    req_s2_2, parts_s2_2, toks_s2_2, _ = call_protect("<v O'Brien>Hello</v> <v O'Malley>Hi</v>")
    suite.check(
        "S2-TagQuotes",
        "<v O'Brien>Hello</v> <v O'Malley>Hi</v> protects each tag separately without swallowing 'Hello'",
        parts_s2_2 == ["<v O'Brien>", "</v>", "<v O'Malley>", "</v>"]
        and len(toks_s2_2) == 4
        and req_s2_2 == f"{toks_s2_2[0]}Hello{toks_s2_2[1]} {toks_s2_2[2]}Hi{toks_s2_2[3]}",
        f"parts={parts_s2_2!r}, req={req_s2_2!r}",
    )

    req_s2_3, parts_s2_3, toks_s2_3, _ = call_protect("<font color='#fff'>Hi</font>")
    suite.check(
        "S2-TagQuotes",
        "<font color='#fff'>Hi</font> protects single-quoted attribute tag cleanly",
        parts_s2_3 == ["<font color='#fff'>", "</font>"]
        and len(toks_s2_3) == 2
        and req_s2_3 == f"{toks_s2_3[0]}Hi{toks_s2_3[1]}",
        f"parts={parts_s2_3!r}, req={req_s2_3!r}",
    )

    # ------------------------------------------------------------------
    # S3: Additional HTTP Authorization Schemes in RedactSecrets
    # ------------------------------------------------------------------
    s3_cases: List[Tuple[str, str, List[str]]] = [
        (
            "S3: Authorization Api-Key",
            "Authorization: Api-Key secret123",
            ["secret123"],
        ),
        (
            "S3: Authorization Negotiate",
            "Authorization: Negotiate YIIabc==",
            ["YIIabc==", "YIIabc"],
        ),
        (
            "S3: Authorization NTLM",
            "Authorization: NTLM TlRMTV=",
            ["TlRMTV=", "TlRMTV"],
        ),
        (
            "S3: Authorization OAuth",
            'Authorization: OAuth oauth_consumer_key="abc", oauth_signature="xyz"',
            ["abc", "xyz"],
        ),
        (
            "S3: Authorization AWS4-HMAC-SHA256",
            "Authorization: AWS4-HMAC-SHA256 Credential=AKIA123, Signature=deadbeef",
            ["AKIA123", "deadbeef"],
        ),
    ]
    for label, inp, forbidden in s3_cases:
        vm.reset()
        out_s3 = vm.call_func("RedactSecrets", inp)
        leaked = [s for s in forbidden if s in out_s3]
        suite.check("S3-AuthSchemes", label, len(leaked) == 0, f"leaked={leaked}, out={out_s3!r}")
        out_s3_2 = vm.call_func("RedactSecrets", out_s3)
        suite.eq("S3-Idempotency", f"Idempotent: {label}", out_s3_2, out_s3)

    # ------------------------------------------------------------------
    # S4: JSON-Escaped URL Userinfo in RedactSecrets
    # ------------------------------------------------------------------
    s4_inp = r'{"error":"upstream https:\/\/user:pass@proxy.internal\/api failed"}'
    vm.reset()
    out_s4 = vm.call_func("RedactSecrets", s4_inp)
    s4_leaked = [s for s in ("user:pass", "user:", ":pass") if s in out_s4]
    suite.check(
        "S4-EscapedUrlUserinfo",
        "JSON-escaped https:\\/\\/user:pass@proxy.internal\\/api redacted",
        len(s4_leaked) == 0,
        f"leaked={s4_leaked}, out={out_s4!r}",
    )
    out_s4_2 = vm.call_func("RedactSecrets", out_s4)
    suite.eq("S4-Idempotency", "Idempotent: JSON-escaped URL userinfo", out_s4_2, out_s4)

    # ------------------------------------------------------------------
    # Round 5 Defect #1: URL-Escape False-Positive & True-Positive Regressions
    # ------------------------------------------------------------------
    r5_tr_fp_cases = [
        ("R5-D1-FP: <i>20%</i> discount -> <i>%20</i> indirim", "<i>20%</i> discount", "__POT_TAG_A__%20__POT_TAG_B__ indirim", "<i>%20</i> indirim"),
        ("R5-D1-FP: <i>20%</i> -> <i>%20</i>", "<i>20%</i>", "__POT_TAG_A__%20__POT_TAG_B__", "<i>%20</i>"),
        ("R5-D1-FP: It grew (20%). -> Büyüdü (%20).", "It grew (20%).", "Büyüdü (%20).", "Büyüdü (%20)."),
        ('R5-D1-FP: "20%" he said. -> "%20" dedi.', '"20%" he said.', '"%20" dedi.', '"%20" dedi.'),
        ("R5-D1-FP: 10%-20% of this -> Bunun %10-%20'si", "10%-20% of this", "Bunun %10-%20'si", "Bunun %10-%20'si"),
        ("R5-D1-FP: 20% or 21%? -> %20 mi, %21 mi?", "20% or 21%?", "%20 mi, %21 mi?", "%20 mi, %21 mi?"),
        ("R5-D1-FP: 20% to 27% -> %20 ila %27", "20% to 27%", "%20 ila %27", "%20 ila %27"),
        ("R5-D1-FP: 200% to 210% -> %200 ila %210", "200% to 210%", "%200 ila %210", "%200 ila %210"),
        ("R5-D1-FP: 21%-27% -> %21-%27", "21%-27%", "%21-%27", "%21-%27"),
        # Round 5 Pre-Push Review Defect #2: repeated %20 separated by ASCII operator/markup
        ("R5-Rev-D2-FP: 20%-20% -> %20-%20", "20%-20%", "%20-%20", "%20-%20"),
        ("R5-Rev-D2-FP: 20%/20% -> %20/%20", "20%/20%", "%20/%20", "%20/%20"),
        ("R5-Rev-D2-FP: 20%+20% -> %20+%20", "20%+20%", "%20+%20", "%20+%20"),
        (
            "R5-Rev-D2-FP: <i>20%</i>-<i>20%</i> -> <i>%20</i>-<i>%20</i>",
            "<i>20%</i>-<i>20%</i>",
            "__POT_TAG_A__%20__POT_TAG_B__-__POT_TAG_C__%20__POT_TAG_D__",
            "<i>%20</i>-<i>%20</i>",
        ),
        # Round 5 Pre-Push Review Defect #3: Turkish %20 adjacent to typographic Unicode punctuation
        ("R5-Rev-D3-FP: 10%-20% of this -> Bunun %10–%20'si", "10%-20% of this", "Bunun %10–%20'si", "Bunun %10–%20'si"),
        ('R5-Rev-D3-FP: "20%" he said. -> “%20” dedi.', '"20%" he said.', "“%20” dedi.", "“%20” dedi."),
        ('R5-Rev-D3-FP: "20%" he said. -> «%20» dedi.', '"20%" he said.', "«%20» dedi.", "«%20» dedi."),
        ("R5-Rev-D3-FP: 20%–21% -> %20–%21", "20%–21%", "%20–%21", "%20–%21"),
    ]
    for label, orig, model_out, expected in r5_tr_fp_cases:
        vm.reset()
        suite.eq(
            "R5-D1-UrlEscape-FP",
            f"IsLikelyUrlEncodedOutput == False (model_out): {label}",
            vm.call_func("IsLikelyUrlEncodedOutput", model_out, orig),
            False,
        )
        if expected != model_out:
            suite.eq(
                "R5-D1-UrlEscape-FP",
                f"IsLikelyUrlEncodedOutput == False (restored): {label}",
                vm.call_func("IsLikelyUrlEncodedOutput", expected, orig),
                False,
            )
        out_r5, _, _ = run_translate(
            vm,
            orig,
            "English",
            "Turkish",
            [(200, make_chat_json(model_out)), (200, make_chat_json("RETRY_WAS_CALLED"))],
            enable_retry=True,
            max_retries=1,
        )
        suite.check(
            "R5-D1-UrlEscape-FP",
            f"Translate preserves exact text without retry/drop: {label}",
            out_r5 == expected and len(vm.http_calls) == 1,
            f"expected={expected!r}, actual={out_r5!r}, http_calls={len(vm.http_calls)}",
        )

    r5_tp_cases = [
        ("R5-D1-TP: don%27t%20stop", "멈추지 마", "Korean", "English", "don%27t%20stop", "don't stop"),
        ("R5-D1-TP: Hello%2C%20world%21", "안녕, 세상!", "Korean", "English", "Hello%2C%20world%21", "Hello, world!"),
        ("R5-D1-TP: __POT_TAG_A__Hello%20world__POT_TAG_B__", "<i>안녕 세상</i>", "Korean", "English", "__POT_TAG_A__Hello%20world__POT_TAG_B__", "<i>Hello world</i>"),
        ("R5-D1-TP: <br%20/>", "Line1\nLine2", "Korean", "English", "Line1<br%20/>Line2", "Line1\nLine2"),
        ("R5-D1-TP: foo%20%2520bar -> foo %20bar", "foo %20bar", "Korean", "English", "foo%20%2520bar", "foo %20bar"),
        ("R5-D1-TP: 안녕%20하세요", "Hello", "English", "Korean", "안녕%20하세요", "안녕 하세요"),
        # Round 5 Pre-Push Review Defect #4: %20 preceded by sentence/closing punctuation or placeholder token
        ("R5-Rev-D4-TP: Wait.%20Stop.", "잠깐. 멈춰.", "Korean", "English", "Wait.%20Stop.", "Wait. Stop."),
        ("R5-Rev-D4-TP: Hello!%20World", "안녕! 세상", "Korean", "English", "Hello!%20World", "Hello! World"),
        ("R5-Rev-D4-TP: (Yes)%20No", "(네) 아니오", "Korean", "English", "(Yes)%20No", "(Yes) No"),
        ("R5-Rev-D4-TP: Hello,%20world", "안녕, 세상", "Korean", "English", "Hello,%20world", "Hello, world"),
        (
            "R5-Rev-D4-TP: __POT_TAG_A__Hello__POT_TAG_B__%20world",
            "<i>안녕</i> 세상",
            "Korean",
            "English",
            "__POT_TAG_A__Hello__POT_TAG_B__%20world",
            "<i>Hello</i> world",
        ),
    ]
    for label, orig, src_lang, dst_lang, model_out, expected in r5_tp_cases:
        vm.reset()
        suite.eq(
            "R5-D1-UrlEscape-TP",
            f"IsLikelyUrlEncodedOutput == True: {label}",
            vm.call_func("IsLikelyUrlEncodedOutput", model_out, orig),
            True,
        )
        out_tp, _, _ = run_translate(
            vm,
            orig,
            src_lang,
            dst_lang,
            [(200, make_chat_json(model_out))],
            enable_retry=False,
        )
        suite.eq("R5-D1-UrlEscape-TP", f"Translate decodes: {label}", out_tp, expected)

    vm.reset()
    suite.eq(
        "R5-D1-UrlEscape-TP",
        "IsLikelyUrlEncodedOutput == True: bare <br%20/>",
        vm.call_func("IsLikelyUrlEncodedOutput", "<br%20/>", "Line1\nLine2"),
        True,
    )

    # ------------------------------------------------------------------
    # Round 5 Part B: ServerLogin + Cache Hit + ServerLogout Wipe
    # ------------------------------------------------------------------
    vm.reset()
    vm.set_global("EnableSubtitleCache", True)
    vm.set_global("EnableQualityRetry", False)
    vm.set_global("DebugMode", False)
    login_ok = vm.call_func("ServerLogin", "openai/gpt-4o-mini", "sk-or-v1-cachetest999")
    suite.check(
        "R5-LoginCacheLogout",
        "ServerLogin succeeds and stores runtime_model and api_key",
        login_ok == "200 ok"
        and vm.get_global("runtime_model") == "openai/gpt-4o-mini"
        and vm.get_global("api_key") == "sk-or-v1-cachetest999",
        f"login={login_ok!r}, model={vm.get_global('runtime_model')!r}, key={vm.get_global('api_key')!r}",
    )
    vm.set_http_responses([(200, make_chat_json("안녕하세요")), (200, make_chat_json("SHOULD_NOT_CALL"))])
    src_c1 = VarBox(ASString(b"English"))
    dst_c1 = VarBox(ASString(b"Korean"))
    res_c1 = vm.call_func("Translate", "Hello cache", src_c1, dst_c1)
    src_c2 = VarBox(ASString(b"English"))
    dst_c2 = VarBox(ASString(b"Korean"))
    res_c2 = vm.call_func("Translate", "Hello cache", src_c2, dst_c2)
    suite.check(
        "R5-LoginCacheLogout",
        "Two identical Translate calls make 1 HTTP call (cache hit on 2nd)",
        res_c1 == "안녕하세요"
        and res_c2 == "안녕하세요"
        and src_c2.val.to_str() == "UTF8"
        and dst_c2.val.to_str() == "UTF8"
        and len(vm.http_calls) == 1
        and len(vm.get_global("CacheKeys")) == 1
        and len(vm.get_global("CacheValues")) == 1,
        f"res1={res_c1!r}, res2={res_c2!r}, http_calls={len(vm.http_calls)}, cache_len={len(vm.get_global('CacheKeys'))}",
    )
    vm.call_func("ServerLogout")
    suite.check(
        "R5-LoginCacheLogout",
        "ServerLogout clears api_key, runtime_model, and cache",
        vm.get_global("api_key") == ""
        and vm.get_global("runtime_model") == ""
        and vm.get_global("CacheKeys") == []
        and vm.get_global("CacheValues") == [],
        f"key={vm.get_global('api_key')!r}, model={vm.get_global('runtime_model')!r}, cache={vm.get_global('CacheKeys')!r}",
    )
    src_c3 = VarBox(ASString(b"English"))
    dst_c3 = VarBox(ASString(b"Korean"))
    res_c3 = vm.call_func("Translate", "Hello cache", src_c3, dst_c3)
    suite.check(
        "R5-LoginCacheLogout",
        "Translate after ServerLogout returns '' with 0 new HTTP calls",
        res_c3 == "" and len(vm.http_calls) == 1,
        f"res3={res_c3!r}, http_calls={len(vm.http_calls)}",
    )

    # ------------------------------------------------------------------
    # Round 5 Part B: BuildPostBody Privacy Constraints
    # ------------------------------------------------------------------
    vm.reset()
    vm.set_global("DenyProviderDataCollection", True)
    vm.set_global("RequireZeroDataRetention", True)
    priv_body = vm.call_func("BuildPostBody", "sys", "hello")
    priv_parsed = json.loads(priv_body)
    suite.eq(
        "R5-Privacy",
        "BuildPostBody emits provider.data_collection='deny' and provider.zdr=true",
        priv_parsed.get("provider"),
        {"data_collection": "deny", "zdr": True},
    )

    # ------------------------------------------------------------------
    # Round 5 Part B: ProtectMarkup > 128 Fragments Overflow Abort
    # ------------------------------------------------------------------
    overflow_input = "<i>x</i>" * 65  # 130 tags > 128 ProtectionTokens
    _, _, ov_toks, ov_flag = call_protect(overflow_input)
    suite.check(
        "R5-MarkupOverflow",
        "ProtectMarkup sets protectionOverflow=true on > 128 markup fragments",
        ov_flag is True and len(ov_toks) == 128,
        f"ov_flag={ov_flag!r}, toks={len(ov_toks)}",
    )
    out_ov_silent, _, _ = run_translate(
        vm, overflow_input, "English", "Korean", [(200, make_chat_json("SHOULD_NOT_CALL"))], debug_mode=False
    )
    suite.check(
        "R5-MarkupOverflow",
        "Translate aborts with '' and 0 HTTP calls on markup overflow (DebugMode=false)",
        out_ov_silent == "" and len(vm.http_calls) == 0,
        f"out={out_ov_silent!r}, http_calls={len(vm.http_calls)}",
    )
    out_ov_dbg, src_ov_dbg, dst_ov_dbg = run_translate(
        vm, overflow_input, "English", "Korean", [(200, make_chat_json("SHOULD_NOT_CALL"))], debug_mode=True
    )
    suite.check(
        "R5-MarkupOverflow",
        "Translate returns debug error with UTF8 langs and 0 HTTP calls on markup overflow (DebugMode=true)",
        ("too many markup fragments" in out_ov_dbg)
        and src_ov_dbg == "UTF8"
        and dst_ov_dbg == "UTF8"
        and len(vm.http_calls) == 0,
        f"out={out_ov_dbg!r}, src={src_ov_dbg!r}, dst={dst_ov_dbg!r}, http_calls={len(vm.http_calls)}",
    )

    # ------------------------------------------------------------------
    # Round 6: Trim Fidelity, Collision, Redaction, JSON, SSE, Fence, Cap
    # ------------------------------------------------------------------

    # R6 Trim fidelity: real PotPlayer string::Trim() trims only ASCII space
    vm.reset()
    suite.eq(
        "R6-TrimFidelity",
        "CleanTranslatedText: <thought>plan</thought>\\n안녕하세요 -> 안녕하세요 under space-only Trim",
        vm.call_func("CleanTranslatedText", "<thought>plan</thought>\n안녕하세요", "Korean", "Hello"),
        "안녕하세요",
    )
    vm.reset()
    suite.eq(
        "R6-TrimFidelity",
        "CleanTranslatedText: plan\\n</think>\\n안녕하세요 -> 안녕하세요 under space-only Trim",
        vm.call_func("CleanTranslatedText", "plan\n</think>\n안녕하세요", "Korean", "Hello"),
        "안녕하세요",
    )
    vm.reset()
    suite.eq(
        "R6-TrimFidelity",
        "TrimWhitespace strips ASCII space/tab/CR/LF/VT/FF on both ends",
        vm.call_func("TrimWhitespace", " \t\r\n\x0B\x0Cx \t\r\n\x0B\x0C"),
        "x",
    )
    out_ws_r6, _, _ = run_translate(
        vm, "\t\r\n ", "English", "Korean", [(200, make_chat_json("SHOULD_NOT_CALL"))]
    )
    suite.check(
        "R6-TrimFidelity",
        "Translate whitespace-only input returns '' with 0 HTTP calls",
        out_ws_r6 == "" and len(vm.http_calls) == 0,
        f"out={out_ws_r6!r}, http_calls={len(vm.http_calls)}",
    )
    trim_probe = ASString(b"\tx\t")
    trim_probe.Trim()
    suite.check(
        "R6-TrimFidelity",
        "Interpreter ASString.Trim() no-arg trims only ASCII space (PotPlayer fidelity)",
        trim_probe.val == b"\tx\t" and ASString(b"  x  ").Trim().val == b"x",
        f"probe={trim_probe.val!r}",
    )

    # R6 overlapping protected tokens
    vm.reset()
    overlap_text = "__POT_TAG__POT_TAG_99__"
    suite.eq(
        "R6-OverlapTokens",
        "HasInvalidProtectedTokens detects overlapping __POT_TAG_99__",
        vm.call_func("HasInvalidProtectedTokens", overlap_text, [], [], ""),
        True,
    )
    suite.eq(
        "R6-OverlapTokens",
        "MaskProtectionTokensWithSpaces masks overlapping __POT_TAG_99__ to space",
        vm.call_func("MaskProtectionTokensWithSpaces", overlap_text),
        "__POT_TAG ",
    )

    # R6 extended redaction
    r6_redaction_cases: List[Tuple[str, str, List[str]]] = [
        ("R6: sk-proj- token", "Failed key sk-proj-abcdefghijklmnop1234", ["sk-proj-abcdefghijklmnop1234"]),
        ("R6: sk-ant- token", "Failed key sk-ant-api03-abcdefghijklmnop", ["sk-ant-api03-abcdefghijklmnop"]),
        ("R6: sk-svcacct- token", "Failed key sk-svcacct-abcdefghijklmnop", ["sk-svcacct-abcdefghijklmnop"]),
        ("R6: gsk_ token", "Failed key gsk_abcdefghijklmnop", ["gsk_abcdefghijklmnop"]),
        ("R6: hf_ token", "Failed key hf_abcdefghijklmnop", ["hf_abcdefghijklmnop"]),
        ("R6: xai- token", "Failed key xai-abcdefghijklmnop", ["xai-abcdefghijklmnop"]),
        ("R6: ghp_ token", "Failed key ghp_abcdefghijklmnop", ["ghp_abcdefghijklmnop"]),
        ("R6: gho_ token", "Failed key gho_abcdefghijklmnop", ["gho_abcdefghijklmnop"]),
        ("R6: github_pat_ token", "Failed key github_pat_11ABCDEFG_abcdefghijklmnop", ["github_pat_11ABCDEFG_abcdefghijklmnop"]),
        ("R6: generic sk- long suffix", "Failed key sk-abcdefghijklmnop", ["sk-abcdefghijklmnop"]),
        ("R6: Cookie header", "Cookie: session=secretcookie123", ["secretcookie123"]),
        ("R6: Set-Cookie header", "Set-Cookie: session=secretset123", ["secretset123"]),
        ("R6: auth_token colon", "auth_token: secretauth123", ["secretauth123"]),
        ("R6: refresh_token colon", "refresh_token: secretrefresh123", ["secretrefresh123"]),
        ("R6: client_secret colon", "client_secret: secretclient123", ["secretclient123"]),
        ("R6: x-api-key equals", "x-api-key=secretxapi123", ["secretxapi123"]),
        ("R6: x-auth-token equals", "x-auth-token=secretxauth123", ["secretxauth123"]),
        ("R6: refresh_token equals", "refresh_token=secretrefresh123", ["secretrefresh123"]),
        ("R6: client_secret equals", "client_secret=secretclient123", ["secretclient123"]),
        ("R6: JSON-escaped api_key quote", r'{"api_key": "prov_secret_quote\"still_secret"}', ["prov_secret_quote", "still_secret"]),
        ("R6: JSON-escaped api_key backslash", r'{"api_key": "prov_secret_slash\\still_secret"}', ["prov_secret_slash", "still_secret"]),
        ("R6: escaped key api_key", r'{\"api_key\": \"prov_secret_escaped_value\"}', ["prov_secret_escaped_value"]),
    ]
    for label, inp, forbidden in r6_redaction_cases:
        vm.reset()
        out_r6_red = vm.call_func("RedactSecrets", inp)
        leaked = [s for s in forbidden if s in out_r6_red]
        suite.check("R6-ExtendedRedaction", label, len(leaked) == 0, f"leaked={leaked}, out={out_r6_red!r}")
        out_r6_red2 = vm.call_func("RedactSecrets", out_r6_red)
        suite.eq("R6-ExtendedRedaction-Idempotency", f"Idempotent: {label}", out_r6_red2, out_r6_red)

    vm.reset()
    short_in = "Model name sk-short stays visible"
    suite.eq(
        "R6-ExtendedRedaction",
        "Generic sk- with <16 char suffix (sk-short) is NOT redacted",
        vm.call_func("RedactSecrets", short_in),
        short_in,
    )
    short15_in = "Model name sk-123456789012345 stays visible"
    suite.eq(
        "R6-ExtendedRedaction",
        "Generic sk- with 15 char suffix is NOT redacted",
        vm.call_func("RedactSecrets", short15_in),
        short15_in,
    )
    long16_in = "Model name sk-1234567890123456 hidden"
    long16_out = vm.call_func("RedactSecrets", long16_in)
    suite.check(
        "R6-ExtendedRedaction",
        "Generic sk- with 16 char suffix IS redacted",
        "sk-1234567890123456" not in long16_out,
        f"out={long16_out!r}",
    )

    # R6 DebugReturn UTF-8-safe 512-byte cap
    vm.reset()
    vm.set_global("DebugMode", True)
    long_debug = ("가" * 121) + ("😀" * 200)
    out_dbg_cap = vm.call_func("DebugReturn", long_debug)
    out_dbg_bytes = out_dbg_cap.encode("utf-8")
    suite.check(
        "R6-DebugReturnCap",
        "DebugReturn truncates multi-byte Korean/emoji safely within 512-byte cap (+optional suffix)",
        len(out_dbg_bytes) <= 536
        and out_dbg_cap.endswith("...")
        and "\ufffd" not in out_dbg_cap
        and len(out_dbg_cap) < len(long_debug),
        f"bytes={len(out_dbg_bytes)}, chars={len(out_dbg_cap)}, endsWithEllipsis={out_dbg_cap.endswith('...')}, hasReplacement={chr(0xFFFD) in out_dbg_cap}",
    )
    vm.reset()
    vm.set_global("DebugMode", False)
    suite.eq(
        "R6-DebugReturnCap",
        "DebugReturn returns '' when DebugMode=false",
        vm.call_func("DebugReturn", "secret"),
        "",
    )

    # R6.2 explicit CapUtf8Bytes boundary tests
    cap_utf8_simple_cases: List[Tuple[str, str, int, str]] = [
        ("maxBytes=0 -> ''", "abcdef", 0, ""),
        ("maxBytes=-1 -> ''", "abcdef", -1, ""),
        ("maxBytes=1 on ASCII", "abcdef", 1, "a"),
        ("maxBytes=2 on ASCII", "abcdef", 2, "ab"),
        ("maxBytes=3 on ASCII", "abcdef", 3, "abc"),
        ("maxBytes=2 on 3-byte 가 -> ''", "가", 2, ""),
        ("maxBytes=3 on 3-byte 가 -> 가", "가", 3, "가"),
        ("maxBytes=3 on 4-byte 😀 -> ''", "😀", 3, ""),
        ("maxBytes=4 on 4-byte 😀 -> 😀", "😀", 4, "😀"),
    ]
    for label, text, max_bytes, expected in cap_utf8_simple_cases:
        vm.reset()
        suite.eq(
            "R6-CapUtf8Bytes",
            f"CapUtf8Bytes {label}",
            vm.call_func("CapUtf8Bytes", text, max_bytes),
            expected,
        )

    cap_utf8_cut_cases: List[Tuple[str, str, int]] = [
        ("2-byte é boundary cut at 10 bytes", "é" * 10, 10),
        ("3-byte 가 boundary cut at 10 bytes", "가" * 10, 10),
        ("4-byte 😀 boundary cut at 10 bytes", "😀" * 5, 10),
        ("2-byte é boundary cut at 512 bytes", "é" * 300, 512),
        ("3-byte 가 boundary cut at 512 bytes", "가" * 200, 512),
        ("4-byte 😀 boundary cut at 512 bytes", "😀" * 150, 512),
    ]
    for label, text, max_bytes in cap_utf8_cut_cases:
        vm.reset()
        res_cap = vm.call_func("CapUtf8Bytes", text, max_bytes)
        res_cap_bytes = res_cap.encode("utf-8")
        suite.check(
            "R6-CapUtf8Bytes",
            f"CapUtf8Bytes {label}",
            res_cap.endswith("...")
            and len(res_cap_bytes) <= max_bytes
            and "\ufffd" not in res_cap,
            f"res={res_cap!r}, bytes={len(res_cap_bytes)}, maxBytes={max_bytes}",
        )

    # R6 finish_reason precedence
    vm.reset()
    suite.eq(
        "R6-FinishReason",
        "getFinishReason multi-choice [stop, error] -> error",
        vm.call_func("getFinishReason", ASJsonValue({"choices": [{"finish_reason": "stop"}, {"finish_reason": "error"}]})),
        "error",
    )
    suite.eq(
        "R6-FinishReason",
        "getFinishReason multi-choice [stop, content_filter] -> content_filter",
        vm.call_func("getFinishReason", ASJsonValue({"choices": [{"finish_reason": "stop"}, {"finish_reason": "content_filter"}]})),
        "content_filter",
    )
    suite.eq(
        "R6-FinishReason",
        "getFinishReason multi-choice [stop, length] -> length",
        vm.call_func("getFinishReason", ASJsonValue({"choices": [{"finish_reason": "stop"}, {"finish_reason": "length"}]})),
        "length",
    )
    suite.eq(
        "R6-FinishReason",
        "getFinishReason multi-choice [length, error] -> error",
        vm.call_func("getFinishReason", ASJsonValue({"choices": [{"finish_reason": "length"}, {"finish_reason": "error"}]})),
        "error",
    )
    ok, content, err = call_sse(
        'data: {"choices":[{"delta":{"content":"Hi"},"finish_reason":"length"}]}\n\n'
        'data: {"choices":[{"delta":{},"finish_reason":"error"}]}\n\n'
        'data: [DONE]\n\n'
    )
    suite.check(
        "R6-FinishReason",
        "SSE finish_reason length -> error precedence",
        ok and ("OpenRouter stopped the response: error" in err) and content == "",
        f"ok={ok}, content={content!r}, err={err!r}",
    )
    ok, content, err = call_sse(
        'data: {"choices":[{"delta":{"content":"Hi"},"finish_reason":"length"}]}\n\n'
        'data: {"choices":[{"delta":{},"finish_reason":"content_filter"}]}\n\n'
        'data: [DONE]\n\n'
    )
    suite.check(
        "R6-FinishReason",
        "SSE finish_reason length -> content_filter precedence",
        ok and ("OpenRouter stopped the response: content_filter" in err) and content == "",
        f"ok={ok}, content={content!r}, err={err!r}",
    )

    # R6 extractErrorObjectMessage numeric code ranges
    r6_code_cases = [
        ("code=5000000000 isInt64", 5000000000, "error code 5000000000"),
        ("code=-32000000000 isInt64", -32000000000, "error code -32000000000"),
        ("code=4294967295 isUInt", 4294967295, "error code 4294967295"),
        ("code=10000000000000000000 isUInt64", 10000000000000000000, "error code 10000000000000000000"),
    ]
    for label, code_val, expected in r6_code_cases:
        vm.reset()
        suite.eq(
            "R6-ErrorCode",
            label,
            vm.call_func("extractErrorObjectMessage", ASJsonValue({"code": code_val})),
            expected,
        )
    suite.check(
        "R6-ErrorCode",
        "ASJsonValue strict integer range predicates",
        not ASJsonValue(5000000000).isInt()
        and ASJsonValue(5000000000).isInt64()
        and ASJsonValue(-32000000000).isInt64()
        and ASJsonValue(4294967295).isUInt()
        and not ASJsonValue(4294967295).isInt()
        and ASJsonValue(10000000000000000000).isUInt64()
        and not ASJsonValue(10000000000000000000).isUInt()
        and not ASJsonValue(10000000000000000000).isInt64(),
        "strict range predicate mismatch",
    )

    # R6 JSON parser rejects NaN / Infinity / -Infinity
    vm.reset()
    for bad_json in ("NaN", "Infinity", "-Infinity", '{"x": NaN}', '{"x": Infinity}', '{"x": -Infinity}'):
        raw_box = VarBox(ASJsonValue(None))
        parsed_ok = ASJsonReader().parse(ASString(bad_json), raw_box)
        suite.check(
            "R6-JsonConstants",
            f"ASJsonReader.parse rejects {bad_json}",
            parsed_ok is False and raw_box.val.isNull(),
            f"ok={parsed_ok}, val={raw_box.val.data!r}",
        )

    # R6 code fence stripping
    vm.reset()
    suite.eq(
        "R6-CodeFence",
        "StripMarkdownCodeFence strips 4-backtick ````ko block",
        vm.call_func("StripMarkdownCodeFence", "````ko\n안녕하세요\n````"),
        "안녕하세요",
    )
    vm.reset()
    fence_nonlang_in = "```First line of subtitle\nSecond line\n```"
    fence_nonlang_out = vm.call_func("StripMarkdownCodeFence", fence_nonlang_in)
    suite.check(
        "R6-CodeFence",
        "StripMarkdownCodeFence does not delete 'First line of subtitle' from non-language opening line",
        ("First line of subtitle" in fence_nonlang_out) and ("Second line" in fence_nonlang_out),
        f"out={fence_nonlang_out!r}",
    )

    # R6 >1 MB response body safety cap
    vm.reset()
    vm.set_global("api_key", "sk-or-v1-test12345")
    vm.set_global("DebugMode", False)
    vm.set_http_responses([(200, "x" * 1048577)])
    hdr_big = vm.call_func("BuildSendHeader")
    res_big = vm.call_func("SendTranslationRequest", "https://openrouter.ai/api/v1/chat/completions", hdr_big, "sys", "hi")
    err_big = vm.get_global("last_error")
    suite.check(
        "R6-ResponseCap",
        "SendTranslationRequest rejects >1 MB response body with safety-limit error",
        res_big == "" and "HTTP response exceeded 1 MB safety limit." in err_big,
        f"res={res_big!r}, last_error={err_big!r}",
    )

    # R6 UTF-8 percent-encoded output rejected cleanly
    out_pct_utf8, _, _ = run_translate(
        vm,
        "Hello",
        "English",
        "Korean",
        [(200, make_chat_json("%EC%95%88%EB%85%95"))],
        enable_retry=False,
    )
    pct_err = vm.get_global("last_error")
    suite.check(
        "R6-UrlEncoded",
        "UTF-8 percent-encoded output %EC%95%88%EB%85%95 rejected cleanly with EnableQualityRetry=false",
        out_pct_utf8 == "" and pct_err != "",
        f"out={out_pct_utf8!r}, last_error={pct_err!r}",
    )

    # R6 Nested <think>/<thought> block depth handling and mismatched/unclosed rejection
    suite.eq(
        "R6-NestedThink",
        "StripThinkBlocks strips nested <think><think>...</think></think> preserving prefix and suffix",
        vm.call_func("StripThinkBlocks", "Prefix <think>outer <think>inner</think> more</think> Suffix"),
        "Prefix  Suffix",
    )
    suite.eq(
        "R6-NestedThink",
        "StripThinkBlocks strips nested <think><thought>...</thought></think> preserving prefix and suffix",
        vm.call_func("StripThinkBlocks", "Prefix <think>outer <thought>inner</thought> more</think> Suffix"),
        "Prefix  Suffix",
    )
    unclosed_nested = "Visible <think>unclosed <think>inner</think> tail"
    stripped_unclosed_nested = vm.call_func("StripThinkBlocks", unclosed_nested)
    suite.check(
        "R6-NestedThink",
        "Unclosed nested <think><think>...</think> stays flagged by HasUnclosedThinkBlock",
        vm.call_func("HasUnclosedThinkBlock", stripped_unclosed_nested) is True,
        f"stripped={stripped_unclosed_nested!r}",
    )
    out_unclosed_nested, _, _ = run_translate(
        vm, "Hello", "English", "Korean", [(200, make_chat_json(unclosed_nested))], enable_retry=False
    )
    suite.eq(
        "R6-NestedThink",
        "Translate rejects unclosed nested <think><think>...</think>",
        out_unclosed_nested,
        "",
    )
    mismatched_nested = "Prefix <think>a <thought>b</think> c</thought> Suffix"
    stripped_mismatched_nested = vm.call_func("StripThinkBlocks", mismatched_nested)
    suite.check(
        "R6-NestedThink",
        "Mismatched nested <think>...<thought>...</think>...</thought> stays flagged by HasUnclosedThinkBlock",
        vm.call_func("HasUnclosedThinkBlock", stripped_mismatched_nested) is True,
        f"stripped={stripped_mismatched_nested!r}",
    )
    out_mismatched_nested, _, _ = run_translate(
        vm, "Hello", "English", "Korean", [(200, make_chat_json(mismatched_nested))], enable_retry=False
    )
    suite.eq(
        "R6-NestedThink",
        "Translate rejects mismatched nested <think>/<thought>",
        out_mismatched_nested,
        "",
    )

    # R6 Markup scanner bounds & Windows path span caching
    long_ass = "{\\" + ("a" * 2500) + "}"
    suite.eq(
        "R6-MarkupBounds",
        "FindAssTagEnd rejects oversized >2048-char ASS block",
        vm.call_func("FindAssTagEnd", long_ass, 0),
        -1,
    )
    win_path_protected, win_path_parts, _, win_path_overflow = call_protect(
        "C:\\New\\Notes\\Name.txt line1\\Nline2"
    )
    suite.check(
        "R6-MarkupBounds",
        "ProtectMarkup skips multi-segment Windows path \\N while protecting standalone \\N",
        win_path_overflow is False
        and win_path_parts == ["\\N"]
        and win_path_protected.startswith("C:\\New\\Notes\\Name.txt line1")
        and win_path_protected.endswith("line2"),
        f"protected={win_path_protected!r}, parts={win_path_parts!r}",
    )

    # ------------------------------------------------------------------
    # Round 6.2 regression tests
    # ------------------------------------------------------------------

    # R6.2 Defect #1: hadPostSchemeQuote valQuote sync + idempotency
    r62_d1_cases: List[Tuple[str, str, str]] = [
        (
            "R6.2-D1: Authorization Bearer escaped quote",
            'Authorization: Bearer "sec\\"ret"',
            'Authorization: Bearer "[REDACTED]"',
        ),
        (
            "R6.2-D1: JSON Authorization Bearer escaped quotes",
            r'{"Authorization": "Bearer \"secret\""}',
            r'{"Authorization": "Bearer \"[REDACTED]\""}',
        ),
        (
            "R6.2-D1: JSON Authorization Bearer double-escaped quote",
            r'{"Authorization": "Bearer \"sec\\\"ret\""}',
            r'{"Authorization": "Bearer \"[REDACTED]\""}',
        ),
        (
            "R6.2-D1: bare Bearer escaped quote",
            'Bearer "sec\\"ret"',
            'Bearer "[REDACTED]"',
        ),
    ]
    for label, inp, expected in r62_d1_cases:
        vm.reset()
        out_d1 = vm.call_func("RedactSecrets", inp)
        suite.eq("R6.2-Defect1", label, out_d1, expected)
        out_d1_2 = vm.call_func("RedactSecrets", out_d1)
        suite.eq("R6.2-Defect1-Idempotency", f"Idempotent: {label}", out_d1_2, out_d1)

    # R6.2 Defect #2: quoted param after auth scheme + idempotency
    r62_d2_cases: List[Tuple[str, str, str, List[str]]] = [
        (
            "R6.2-D2: Bearer token escaped quote",
            'Authorization: Bearer token="sec\\"ret"',
            "token=",
            ["sec", "ret"],
        ),
        (
            "R6.2-D2: Bearer token comma secret",
            'Authorization: Bearer token="my,secret"',
            "token=",
            ["my", "secret"],
        ),
        (
            "R6.2-D2: Bearer token semicolon secret",
            'Authorization: Bearer token="my;secret"',
            "token=",
            ["my", "secret"],
        ),
        (
            "R6.2-D2: Bearer token space secret",
            'Authorization: Bearer token="part1 part2"',
            "token=",
            ["part1", "part2"],
        ),
        (
            "R6.2-D2: Bearer jwt space secret",
            'Authorization: Bearer jwt="a b"',
            "jwt=",
            ["a b"],
        ),
        (
            "R6.2-D2: JSON Token token quoted composite secret",
            r'{"Authorization": "Token token=\"a b, c; d\""}',
            "token=",
            ["a b", "c", "d"],
        ),
    ]
    for label, inp, must_keep, forbidden in r62_d2_cases:
        vm.reset()
        out_d2 = vm.call_func("RedactSecrets", inp)
        leaked = [s for s in forbidden if s in out_d2]
        suite.check(
            "R6.2-Defect2",
            label,
            must_keep in out_d2 and "[REDACTED]" in out_d2 and len(leaked) == 0,
            f"out={out_d2!r}, leaked={leaked}, must_keep={must_keep!r}",
        )
        out_d2_2 = vm.call_func("RedactSecrets", out_d2)
        suite.eq("R6.2-Defect2-Idempotency", f"Idempotent: {label}", out_d2_2, out_d2)

    vm.reset()
    out_d2_bare_jwt = vm.call_func("RedactSecrets", 'Bearer jwt="a b"')
    suite.eq(
        "R6.2-Defect2",
        "R6.2-D2: bare Bearer jwt space secret",
        out_d2_bare_jwt,
        'Bearer jwt="[REDACTED]"',
    )
    suite.eq(
        "R6.2-Defect2-Idempotency",
        "Idempotent: R6.2-D2 bare Bearer jwt space secret",
        vm.call_func("RedactSecrets", out_d2_bare_jwt),
        out_d2_bare_jwt,
    )

    vm.reset()
    d2_empty_expected = 'Authorization: Bearer token=""'
    out_d2_empty = vm.call_func("RedactSecrets", d2_empty_expected)
    suite.eq(
        "R6.2-Defect2",
        "R6.2-D2: empty quoted token param unchanged",
        out_d2_empty,
        d2_empty_expected,
    )
    suite.eq(
        "R6.2-Defect2-Idempotency",
        "Idempotent: R6.2-D2 empty quoted token param",
        vm.call_func("RedactSecrets", out_d2_empty),
        out_d2_empty,
    )

    vm.reset()
    out_d2_unclosed = vm.call_func("RedactSecrets", 'Authorization: Bearer token="unclosed')
    suite.eq(
        "R6.2-Defect2",
        "R6.2-D2: unclosed quoted token param redacted preserving token=\"",
        out_d2_unclosed,
        'Authorization: Bearer token="[REDACTED]',
    )
    suite.eq(
        "R6.2-Defect2-Idempotency",
        "Idempotent: R6.2-D2 unclosed quoted token param",
        vm.call_func("RedactSecrets", out_d2_unclosed),
        out_d2_unclosed,
    )

    # R6.2 Defect #3: fused overlapping protected tokens
    vm.reset()
    suite.eq(
        "R6.2-Defect3",
        "HasInvalidProtectedTokens detects fused overlapping protected tokens",
        vm.call_func(
            "HasInvalidProtectedTokens",
            "__POT_TAG_A__POT_TAG_99__",
            ["<i>"],
            ["__POT_TAG_A__"],
            "<i>hi",
        ),
        True,
    )
    vm.reset()
    suite.eq(
        "R6.2-Defect3",
        "MaskProtectionTokensWithSpaces masks fused overlapping tokens",
        vm.call_func("MaskProtectionTokensWithSpaces", "__POT_TAG_A__POT_TAG_99__"),
        "  ",
    )
    vm.reset()
    suite.eq(
        "R6.2-Defect3",
        "MaskProtectionTokensWithSpaces masks fused token prefix keeping trailing text",
        vm.call_func("MaskProtectionTokensWithSpaces", "__POT_TAG_A__POT_TAG_BROKEN"),
        " POT_TAG_BROKEN",
    )

    # R6.2 Defect #4: 1 MB cap before BOM strip, glued boundary, repeated redaction
    vm.reset()
    vm.set_global("api_key", "sk-or-v1-test12345")
    vm.set_global("DebugMode", False)
    bom_big_body = b"\xEF\xBB\xBF" + b"x" * 1048574
    suite.eq(
        "R6.2-Defect4",
        "Constructed BOM-prefixed response body is 1048577 raw bytes",
        len(bom_big_body),
        1048577,
    )
    vm.set_http_responses([(200, bom_big_body)])
    hdr_bom_big = vm.call_func("BuildSendHeader")
    res_bom_big = vm.call_func(
        "SendTranslationRequest",
        "https://openrouter.ai/api/v1/chat/completions",
        hdr_bom_big,
        "sys",
        "hi",
    )
    err_bom_big = vm.get_global("last_error")
    suite.check(
        "R6.2-Defect4",
        "SendTranslationRequest enforces 1 MB cap before BOM strip",
        res_bom_big == "" and "HTTP response exceeded 1 MB safety limit." in err_bom_big,
        f"res={res_bom_big!r}, last_error={err_bom_big!r}",
    )

    vm.reset()
    glued_in = 'api_key:secret"token":"val"'
    out_glued = vm.call_func("RedactSecrets", glued_in)
    suite.check(
        "R6.2-Defect4",
        "RedactSecrets redacts glued api_key/token boundary secrets",
        "secret" not in out_glued
        and "val" not in out_glued
        and out_glued.count("[REDACTED]") >= 2,
        f"out={out_glued!r}",
    )
    suite.eq(
        "R6.2-Defect4-Idempotency",
        "Idempotent: glued api_key/token boundary",
        vm.call_func("RedactSecrets", out_glued),
        out_glued,
    )

    vm.reset()
    repeated_in = "token=abc123 " * 150
    out_repeated = vm.call_func("RedactSecrets", repeated_in)
    suite.check(
        "R6.2-Defect4",
        "RedactSecrets handles 150 repeated token= secrets cleanly",
        "abc123" not in out_repeated and out_repeated.count("[REDACTED]") == 150,
        f"count={out_repeated.count('[REDACTED]')}, len={len(out_repeated)}",
    )
    suite.eq(
        "R6.2-Defect4-Idempotency",
        "Idempotent: 150 repeated token= secrets",
        vm.call_func("RedactSecrets", out_repeated),
        out_repeated,
    )

    # R6.2 Defect #5: asymmetric single-line code fence backticks
    vm.reset()
    suite.eq(
        "R6.2-Defect5",
        "StripMarkdownCodeFence leaves asymmetric backticks unchanged",
        vm.call_func("StripMarkdownCodeFence", "```hello````"),
        "```hello````",
    )
    vm.reset()
    suite.eq(
        "R6.2-Defect5",
        "StripMarkdownCodeFence strips balanced single-line fence",
        vm.call_func("StripMarkdownCodeFence", "```hello```"),
        "hello",
    )

    # R6.2 Sibling PR #7 parity
    vm.reset()
    suite.eq(
        "R6.2-PR7Parity",
        "IsLikelyUrlEncodedOutput True: Wait.%20Stop please",
        vm.call_func("IsLikelyUrlEncodedOutput", "Wait.%20Stop please", "wait stop please"),
        True,
    )
    vm.reset()
    suite.eq(
        "R6.2-PR7Parity",
        "IsLikelyUrlEncodedOutput True: token-token bridged %20 between protected tags",
        vm.call_func(
            "IsLikelyUrlEncodedOutput",
            "__POT_TAG_A__Hello__POT_TAG_B__%20__POT_TAG_C__world__POT_TAG_D__",
            "<i>Hello</i> <b>world</b>",
        ),
        True,
    )
    vm.reset()
    suite.eq(
        "R6.2-PR7Parity",
        "IsLikelyUrlEncodedOutput True: protected tag bridged %20 before word",
        vm.call_func(
            "IsLikelyUrlEncodedOutput",
            "__POT_TAG_A__Hello__POT_TAG_B__%20world again",
            "<i>Hello</i> world again",
        ),
        True,
    )
    vm.reset()
    suite.eq(
        "R6.2-PR7Parity",
        "IsLikelyUrlEncodedOutput False: protected <i>20%</i> %20 before word",
        vm.call_func(
            "IsLikelyUrlEncodedOutput",
            "Hello __POT_TAG_A__%20__POT_TAG_B__ world",
            "Hello <i>20%</i> world",
        ),
        False,
    )
    vm.reset()
    suite.eq(
        "R6.2-PR7Parity",
        "IsLikelyUrlEncodedOutput False: Turkish %20 discount with protected <i>20%</i>",
        vm.call_func(
            "IsLikelyUrlEncodedOutput",
            "__POT_TAG_A__%20__POT_TAG_B__ indirim",
            "<i>20%</i> discount",
        ),
        False,
    )
    vm.reset()
    suite.eq(
        "R6.2-PR7Parity",
        "StripThinkBlocks strips 200 repeated </think> closers",
        vm.call_func("StripThinkBlocks", "</think>" * 200 + "ok"),
        "ok",
    )

    # ------------------------------------------------------------------
    # Round 7 (R7-BearerRedaction) regression tests
    # ------------------------------------------------------------------
    r7_bearer_cases: List[Tuple[str, str, str]] = [
        (
            "R7: Bearer base64 rejected",
            'Bearer dXNlcjpwYXNz= rejected',
            'Bearer [REDACTED] rejected',
        ),
        (
            "R7: Bearer base64 comma retry",
            'Bearer dXNlcjpwYXNz=, retry',
            'Bearer [REDACTED], retry',
        ),
        (
            "R7: Bearer base64 world rejected",
            'Bearer d29ybGQ= rejected',
            'Bearer [REDACTED] rejected',
        ),
        (
            "R7: Bearer base64 world comma retry",
            'Bearer d29ybGQ=, retry',
            'Bearer [REDACTED], retry',
        ),
        (
            "R7: JSON error Invalid Bearer base64",
            r'{"error": "Invalid Bearer dXNlcjpwYXNz="}',
            r'{"error": "Invalid Bearer [REDACTED]"}',
        ),
        (
            "R7: JSON error Invalid Bearer base64 with next",
            r'{"error": "Invalid Bearer dXNlcjpwYXNz=", "next": "ok"}',
            r'{"error": "Invalid Bearer [REDACTED]", "next": "ok"}',
        ),
        (
            "R7: single-quoted dict Invalid Bearer base64",
            "{'error': 'Invalid Bearer dXNlcjpwYXNz='}",
            "{'error': 'Invalid Bearer [REDACTED]'}",
        ),
        (
            "R7: JSON msg Bearer jwt quoted composite",
            r'{"msg": "Bearer jwt=\"part1 part2\""}',
            r'{"msg": "Bearer jwt=\"[REDACTED]\""}',
        ),
        (
            "R7: JSON msg Bearer token quoted composite",
            r'{"msg": "Bearer token=\"part1 part2\""}',
            r'{"msg": "Bearer token=\"[REDACTED]\""}',
        ),
        (
            "R7: JSON msg Bearer quoted composite",
            r'{"msg": "Bearer \"part1 part2\""}',
            r'{"msg": "Bearer \"[REDACTED]\""}',
        ),
        (
            "R7: JSON Authorization Bearer quoted composite",
            r'{"Authorization": "Bearer \"part1 part2\""}',
            r'{"Authorization": "Bearer \"[REDACTED]\""}',
        ),
        (
            "R7: Authorization header Bearer quoted composite",
            'Authorization: Bearer "part1 part2"',
            'Authorization: Bearer "[REDACTED]"',
        ),
        (
            "R7: apostrophe prefix Bearer token quoted composite",
            "Don't fail: Bearer token='part1 part2'",
            "Don't fail: Bearer token='[REDACTED]'",
        ),
        (
            "R7: Bearer token secret rejected",
            'Bearer token=secret rejected',
            'Bearer token=[REDACTED] rejected',
        ),
    ]
    for label, inp, expected in r7_bearer_cases:
        vm.reset()
        out_r7 = vm.call_func("RedactSecrets", inp)
        suite.eq("R7-BearerRedaction", label, out_r7, expected)
        out_r7_2 = vm.call_func("RedactSecrets", out_r7)
        suite.eq(
            "R7-BearerRedaction-Idempotency",
            f"Idempotent: {label}",
            out_r7_2,
            out_r7,
        )

    vm.reset()
    r7_unclosed_in = 'error: Bearer dXNlcjpwYXNz="'
    out_r7_unclosed = vm.call_func("RedactSecrets", r7_unclosed_in)
    suite.check(
        "R7-BearerRedaction",
        "R7: Bearer base64 before unclosed double quote is redacted",
        'dXNlcjpwYXNz' not in out_r7_unclosed,
        f"out={out_r7_unclosed!r}",
    )
    out_r7_unclosed_2 = vm.call_func("RedactSecrets", out_r7_unclosed)
    suite.eq(
        "R7-BearerRedaction-Idempotency",
        "Idempotent: R7 Bearer base64 before unclosed double quote",
        out_r7_unclosed_2,
        out_r7_unclosed,
    )

    vm.reset()
    r7_tok_bearer_in = r'{"token": "Bearer secret123"}'
    out_r7_tok_bearer = vm.call_func("RedactSecrets", r7_tok_bearer_in)
    suite.check(
        "R7-BearerRedaction",
        "R7: JSON token field with Bearer secret is redacted",
        "secret123" not in out_r7_tok_bearer,
        f"out={out_r7_tok_bearer!r}",
    )
    out_r7_tok_bearer_2 = vm.call_func("RedactSecrets", out_r7_tok_bearer)
    suite.eq(
        "R7-BearerRedaction-Idempotency",
        "Idempotent: R7 JSON token field with Bearer secret",
        out_r7_tok_bearer_2,
        out_r7_tok_bearer,
    )

    # Round 7.2 regression cases (Helium final review findings #1-#4 + extra edge cases)
    r72_exact_cases: List[Tuple[str, str, str]] = [
        (
            "R7.2: JSON token field with Basic secret",
            r'{"token": "Basic dXNlcjpwYXNz"}',
            r'{"token": "Basic [REDACTED]"}',
        ),
        (
            "R7.2: Authorization unclosed quoted token param",
            'Authorization: Bearer token="part1 part2',
            'Authorization: Bearer token="[REDACTED]',
        ),
        (
            "R7.2: JSON Authorization unclosed escaped token param",
            r'{"Authorization": "Bearer token=\"part1 part2"}',
            r'{"Authorization": "Bearer token=\"[REDACTED]"}',
        ),
        (
            "R7.2: JSON Authorization unclosed mismatched single quote preserves sibling field",
            '{"Authorization": "Bearer \'part1", "user": "alice"}',
            '{"Authorization": "Bearer \'[REDACTED]", "user": "alice"}',
        ),
        (
            "R7.2: JSON msg unclosed mismatched single quote preserves sibling field",
            '{"msg": "Bearer \'part1", "note": "ok"}',
            '{"msg": "Bearer \'[REDACTED]", "note": "ok"}',
        ),
        (
            "R7.2: quoteScanPos resets lineQuote across lone LF after trailing backslash",
            '"foo\\\nBearer token="part1 part2"',
            '"foo\\\nBearer token="[REDACTED]"',
        ),
        (
            "R7.2: Bearer tab quoted token param",
            'Bearer\ttoken="part1 part2"',
            'Bearer\ttoken="[REDACTED]"',
        ),
        (
            "R7.2: Bearer uppercase TOKEN param rejected",
            'Bearer TOKEN=secret rejected',
            'Bearer TOKEN=[REDACTED] rejected',
        ),
    ]
    for label, inp, expected in r72_exact_cases:
        vm.reset()
        out_r72 = vm.call_func("RedactSecrets", inp)
        suite.eq("R7.2-BearerRedaction", label, out_r72, expected)
        out_r72_2 = vm.call_func("RedactSecrets", out_r72)
        suite.eq("R7.2-BearerRedaction-Idempotency", f"Idempotent: {label}", out_r72_2, out_r72)

    r72_forbidden_cases: List[Tuple[str, str, str]] = [
        ("R7.2: Bearer x-api-key colon header", "Bearer x-api-key: sk_live_abc123", "sk_live_abc123"),
        ("R7.2: Error missing Bearer api_key colon", "Error: missing Bearer api_key: secret123", "secret123"),
        ("R7.2: Bearer x-api-key colon quoted", 'Bearer x-api-key: "secret123"', "secret123"),
        ("R7.2: Bearer base64 before quote next", 'error: Bearer dXNlcjpwYXNz=" next', "dXNlcjpwYXNz"),
    ]
    for label, inp, forbidden in r72_forbidden_cases:
        vm.reset()
        out_r72 = vm.call_func("RedactSecrets", inp)
        suite.check(
            "R7.2-BearerRedaction",
            label,
            forbidden not in out_r72,
            f"forbidden={forbidden!r}, out={out_r72!r}",
        )
        out_r72_2 = vm.call_func("RedactSecrets", out_r72)
        suite.eq("R7.2-BearerRedaction-Idempotency", f"Idempotent: {label}", out_r72_2, out_r72)

    # ------------------------------------------------------------------
    # Round 8 (R8) regression tests
    # ------------------------------------------------------------------
    # 1. R8-QuotedRedaction: ordinary quoted & JSON-escaped quoted values with spaces/delimiters
    r8_quoted_cases: List[Tuple[str, str, str]] = [
        (
            "R8: JSON password with spaces",
            '{"password": "my secret pass"}',
            '{"password": "[REDACTED]"}',
        ),
        (
            "R8: JSON client_secret with semicolon",
            '{"client_secret": "part1;part2"}',
            '{"client_secret": "[REDACTED]"}',
        ),
        (
            "R8: JSON api_key with comma",
            '{"api_key": "abc,def"}',
            '{"api_key": "[REDACTED]"}',
        ),
        (
            "R8: key=quoted password with space",
            'password="hello world"',
            'password="[REDACTED]"',
        ),
        (
            "R8: JSON-escaped secret with space",
            r'{\"secret\": \"part1 part2\"}',
            r'{\"secret\": \"[REDACTED]\"}',
        ),
        (
            "R8: JSON-escaped password with semicolon",
            r'{\"password\": \"abc;def\"}',
            r'{\"password\": \"[REDACTED]\"}',
        ),
        (
            "R8: JSON-escaped single-quoted token with & and space",
            r"{\'token\': \'x&y z\'}",
            r"{\'token\': \'[REDACTED]\'}",
        ),
    ]
    for label, inp, expected in r8_quoted_cases:
        vm.reset()
        out_r8 = vm.call_func("RedactSecrets", inp)
        suite.eq("R8-QuotedRedaction", label, out_r8, expected)
        out_r8_2 = vm.call_func("RedactSecrets", out_r8)
        suite.eq(
            "R8-QuotedRedaction-Idempotency",
            f"Idempotent: {label}",
            out_r8_2,
            out_r8,
        )

    # 2. R8-UrlEncoded: Turkish prefix-percent false positives & true positives
    r8_percent_fp_cases: List[Tuple[str, str, str]] = [
        ("R8: Turkish %20 indirim", "One fifth off", "%20 indirim"),
        ("R8: Turkish %200.", "Two hundred percent.", "%200."),
        ("R8: Turkish %20.", "Twenty percent.", "%20."),
    ]
    for label, orig, translated in r8_percent_fp_cases:
        vm.reset()
        suite.eq(
            "R8-UrlEncoded",
            f"IsLikelyUrlEncodedOutput False: {label}",
            vm.call_func("IsLikelyUrlEncodedOutput", translated, orig),
            False,
        )
        out_r8, s_r8, d_r8 = run_translate(
            vm,
            orig,
            "English",
            "Turkish",
            [(200, make_chat_json(translated))],
            enable_retry=True,
            max_retries=1,
        )
        suite.eq("R8-UrlEncoded", f"Translate preserves: {label}", out_r8, translated)
        suite.eq("R8-UrlEncoded", f"Translate no retry: {label}", len(vm.http_calls), 1)
        suite.eq("R8-UrlEncoded", f"Translate UTF8 langs: {label}", (s_r8, d_r8), ("UTF8", "UTF8"))

    r8_percent_tp_cases: List[Tuple[str, str, str, str]] = [
        ("R8: Hello%20world", "Hello world", "Hello%20world", "Hello world"),
        ("R8: Wait.%20Stop.", "Wait. Stop.", "Wait.%20Stop.", "Wait. Stop."),
        ("R8: Hello%2C%20world%21", "Hello, world!", "Hello%2C%20world%21", "Hello, world!"),
        ("R8: <br%20/>", "a\nb", "<br%20/>", ""),
    ]
    for label, orig, encoded, decoded in r8_percent_tp_cases:
        vm.reset()
        suite.eq(
            "R8-UrlEncoded",
            f"IsLikelyUrlEncodedOutput True: {label}",
            vm.call_func("IsLikelyUrlEncodedOutput", encoded, orig),
            True,
        )
        cleaned = vm.call_func("CleanTranslatedText", encoded, "English", orig)
        suite.eq("R8-UrlEncoded", f"CleanTranslatedText decodes: {label}", cleaned, decoded)

    # 3. R8-MarkupVisibleOrig: Translate passes requestText for visible-text checks
    out_r8_span, s_span, d_span = run_translate(
        vm,
        '<span style="color:red">안녕하세요</span>',
        "Korean",
        "English",
        [(200, make_chat_json("Translation: __POT_TAG_A__Hello__POT_TAG_B__"))],
        enable_retry=True,
        max_retries=1,
    )
    suite.eq(
        "R8-MarkupVisibleOrig",
        "Span style colon does not suppress wrapper stripping",
        out_r8_span,
        '<span style="color:red">Hello</span>',
    )
    suite.eq(
        "R8-MarkupVisibleOrig",
        "Span style colon needs no retry",
        len(vm.http_calls),
        1,
    )
    suite.eq(
        "R8-MarkupVisibleOrig",
        "Span style colon UTF8 langs",
        (s_span, d_span),
        ("UTF8", "UTF8"),
    )

    out_r8_href_dec, s_href_dec, d_href_dec = run_translate(
        vm,
        '<a href="/a%20b%20c">Hello world</a>',
        "English",
        "Spanish",
        [(200, make_chat_json("__POT_TAG_A__Hello%20world__POT_TAG_B__"))],
        enable_retry=False,
    )
    suite.eq(
        "R8-MarkupVisibleOrig",
        "Href %20 does not hide URL-encoded output during clean",
        out_r8_href_dec,
        '<a href="/a%20b%20c">Hello world</a>',
    )
    suite.eq(
        "R8-MarkupVisibleOrig",
        "Href %20 clean UTF8 langs",
        (s_href_dec, d_href_dec),
        ("UTF8", "UTF8"),
    )

    out_r8_href_retry, s_href_retry, d_href_retry = run_translate(
        vm,
        '<a href="/a%20b%20c">Hello world</a>',
        "English",
        "Spanish",
        [
            (200, make_chat_json("__POT_TAG_A__Hello%20world__POT_TAG_B__")),
            (200, make_chat_json("__POT_TAG_A__Hola mundo__POT_TAG_B__")),
        ],
        enable_retry=True,
        max_retries=1,
    )
    suite.eq(
        "R8-MarkupVisibleOrig",
        "Href %20 triggers quality retry and returns clean retry",
        out_r8_href_retry,
        '<a href="/a%20b%20c">Hola mundo</a>',
    )
    suite.eq(
        "R8-MarkupVisibleOrig",
        "Href %20 performed 2 HTTP calls (initial + retry)",
        len(vm.http_calls),
        2,
    )
    suite.eq(
        "R8-MarkupVisibleOrig",
        "Href %20 retry UTF8 langs",
        (s_href_retry, d_href_retry),
        ("UTF8", "UTF8"),
    )

    # 4. SSE non-JSON event: error followed immediately by another event: without blank line
    vm.reset()
    sse_err_no_blank = (
        "event: error\n"
        "data: bad gateway\n"
        "event: message\n"
        'data: {"choices":[{"delta":{"content":"hi"}}]}\n\n'
    )
    out_sse_err, _, _ = run_translate(
        vm,
        "Hello",
        "English",
        "Korean",
        [(200, sse_err_no_blank)],
        enable_retry=False,
        debug_mode=True,
    )
    suite.check(
        "R8-SseErrorFlush",
        "Non-JSON event: error followed by event: message without blank line surfaces error",
        "bad gateway" in out_sse_err.lower() and "hi" not in out_sse_err.lower(),
        f"actual={out_sse_err!r}",
    )

    # Multi-line data: within a single event: error still accumulates
    vm.reset()
    sse_err_multiline = (
        "event: error\n"
        "data: upstream failure\n"
        "data: retry later\n\n"
    )
    out_sse_ml, _, _ = run_translate(
        vm,
        "Hello",
        "English",
        "Korean",
        [(200, sse_err_multiline)],
        enable_retry=False,
        debug_mode=True,
    )
    suite.check(
        "R8-SseErrorFlush",
        "Multi-line data: within a single event: error preserves both lines",
        "upstream failure" in out_sse_ml.lower() and "retry later" in out_sse_ml.lower(),
        f"actual={out_sse_ml!r}",
    )

    # ------------------------------------------------------------------
    # Round 8.2 (R8.2) regression tests
    # ------------------------------------------------------------------

    # 1. R8.2-UrlPreserve: preserve %20/%26 inside http(s):// URLs while decoding outside URLs
    r82_url_orig = "Visit https://example.com/my%20file.pdf?a=1%26b=2 and tomorrow"
    r82_url_raw = "Visitez https://example.com/my%20file.pdf?a=1%26b=2 et%20demain"
    r82_url_expected = "Visitez https://example.com/my%20file.pdf?a=1%26b=2 et demain"
    vm.reset()
    r82_url_cleaned = vm.call_func("CleanTranslatedText", r82_url_raw, "French", r82_url_orig)
    suite.eq(
        "R8.2-UrlPreserve",
        "CleanTranslatedText preserves %20/%26 in URL and decodes outside URL",
        r82_url_cleaned,
        r82_url_expected,
    )
    out_r82_url, s_r82_url, d_r82_url = run_translate(
        vm,
        r82_url_orig,
        "English",
        "French",
        [(200, make_chat_json(r82_url_raw))],
        enable_retry=True,
        max_retries=1,
    )
    suite.eq(
        "R8.2-UrlPreserve",
        "Translate preserves %20/%26 in URL and decodes outside URL",
        out_r82_url,
        r82_url_expected,
    )
    suite.eq("R8.2-UrlPreserve", "Translate UTF8 langs", (s_r82_url, d_r82_url), ("UTF8", "UTF8"))

    # 2. R8.2-WinPath: delimiter and preceding \N handling for Windows drive and UNC paths
    r82_winpath_cases = [
        r"path=C:\NewFolder",
        r'path="C:\NewFolder"',
        r"file:C:\NewFolder",
        r"file://C:\New",
        r"Hello,C:\NewFolder",
        r"dir=\\srv\New",
        r"a;\\srv\New",
    ]
    for wp in r82_winpath_cases:
        wp_req, wp_parts, wp_toks, wp_ov = call_protect(wp)
        suite.check(
            "R8.2-WinPath",
            f"ProtectMarkup leaves path intact: {wp}",
            wp_ov is False and wp_parts == [] and wp_toks == [] and wp_req == wp,
            f"req={wp_req!r}, parts={wp_parts!r}, toks={wp_toks!r}",
        )

    for wp_nl, wp_nl_expected in [
        (r"a\NC:\NewFolder", r"a__POT_TAG_A__C:\NewFolder"),
        (r"a\N\\srv\New", r"a__POT_TAG_A__\\srv\New"),
    ]:
        wp_req, wp_parts, wp_toks, wp_ov = call_protect(wp_nl)
        suite.check(
            "R8.2-WinPath",
            f"ProtectMarkup protects only preceding \\N: {wp_nl}",
            wp_ov is False
            and wp_parts == [r"\N"]
            and wp_toks == ["__POT_TAG_A__"]
            and wp_req == wp_nl_expected,
            f"req={wp_req!r}, parts={wp_parts!r}, toks={wp_toks!r}",
        )

    # 3. R8.2-TokenCaseCollision: case-insensitive __POT_TAG_*__ collision avoidance
    r82_coll_in = "Say __pot_tag_a__ <i>hi</i>"
    vm.reset()
    coll_parts_box = VarBox(ASArray())
    coll_toks_box = VarBox(ASArray())
    coll_ov_box = VarBox(False)
    coll_req = vm.call_func("ProtectMarkup", r82_coll_in, coll_parts_box, coll_toks_box, coll_ov_box)
    coll_parts = [x.to_str() for x in coll_parts_box.val.items]
    coll_toks = [x.to_str() for x in coll_toks_box.val.items]
    suite.check(
        "R8.2-TokenCaseCollision",
        "ProtectMarkup skips __POT_TAG_A__ on lowercase __pot_tag_a__ collision",
        coll_ov_box.val is False
        and coll_parts == ["<i>", "</i>"]
        and coll_toks == ["__POT_TAG_B__", "__POT_TAG_C__"]
        and coll_req == "Say __pot_tag_a__ __POT_TAG_B__hi__POT_TAG_C__",
        f"req={coll_req!r}, parts={coll_parts!r}, toks={coll_toks!r}",
    )
    coll_restored = vm.call_func("RestoreMarkup", coll_req, coll_parts_box, coll_toks_box)
    suite.eq(
        "R8.2-TokenCaseCollision",
        "RestoreMarkup roundtrips cleanly with lowercase __pot_tag_a__",
        coll_restored,
        r82_coll_in,
    )

    # 4. R8.2-FenceLangs: unwrap newly added LangTable ISO codes, reject code languages
    for lang_tag, dst_lang, sample in [
        ("sv", "Swedish", "Hej världen"),
        ("pt-br", "Brazilian Portuguese", "Olá mundo"),
    ]:
        fenced = f"```{lang_tag}\n{sample}\n```"
        suite.eq(
            "R8.2-FenceLangs",
            f"StripMarkdownCodeFence unwraps {lang_tag} ({dst_lang})",
            vm.call_func("StripMarkdownCodeFence", fenced, ""),
            sample,
        )
    for code_tag, sample in [
        ("python", "print('hi')"),
        ("json", '{"a": 1}'),
        ("cs", 'Console.WriteLine("hi");'),
        ("CS", "var x = 1;"),
    ]:
        fenced = f"```{code_tag}\n{sample}\n```"
        suite.eq(
            "R8.2-FenceLangs",
            f"StripMarkdownCodeFence keeps {code_tag} fence intact",
            vm.call_func("StripMarkdownCodeFence", fenced, ""),
            fenced,
        )
    cs_fence = '```cs\nConsole.WriteLine("hi");\n```'
    suite.eq(
        "R8.2-FenceLangs",
        "StripMarkdownCodeFence keeps cs fence intact when dstLang is Czech",
        vm.call_func("StripMarkdownCodeFence", cs_fence, "Czech"),
        cs_fence,
    )
    suite.eq(
        "R8.2-FenceLangs",
        "HasInstructionalWrapper rejects unwrapped cs code fence",
        vm.call_func("HasInstructionalWrapper", cs_fence, "Czech", "Hello"),
        True,
    )
    suite.eq(
        "R8.2-FenceLangs",
        "StripMarkdownCodeFence still unwraps cs when dstLang is explicit 'cs'",
        vm.call_func("StripMarkdownCodeFence", "```cs\nAhoj světe\n```", "cs"),
        "Ahoj světe",
    )

    # ------------------------------------------------------------------
    # Round 8.3 (R8.3) regression tests
    # ------------------------------------------------------------------

    # 1. R8.3-EncodedThink: URL-encoded <think>/<thought> blocks decoded and stripped/rejected
    out_r83_enc1, s_r83_enc1, d_r83_enc1 = run_translate(
        vm,
        "Hello world",
        "Japanese",
        "English",
        [(200, make_chat_json("%3Cthink%3Ereason%3C%2Fthink%3EHello%20world"))],
        enable_retry=False,
    )
    suite.eq(
        "R8.3-EncodedThink",
        "Translate strips URL-encoded think block with %20",
        out_r83_enc1,
        "Hello world",
    )
    suite.eq("R8.3-EncodedThink", "Encoded think with %20 UTF8 langs", (s_r83_enc1, d_r83_enc1), ("UTF8", "UTF8"))

    out_r83_enc2, s_r83_enc2, d_r83_enc2 = run_translate(
        vm,
        "こんにちは世界",
        "Japanese",
        "English",
        [(200, make_chat_json("%3Cthink%3Ereason%3C%2Fthink%3EHello world"))],
        enable_retry=False,
    )
    suite.eq(
        "R8.3-EncodedThink",
        "Translate strips URL-encoded think block with normal spaces",
        out_r83_enc2,
        "Hello world",
    )
    suite.eq("R8.3-EncodedThink", "Encoded think with normal spaces UTF8 langs", (s_r83_enc2, d_r83_enc2), ("UTF8", "UTF8"))

    out_r83_unclosed, _, _ = run_translate(
        vm,
        "こんにちは世界",
        "Japanese",
        "English",
        [(200, make_chat_json("%3Cthink%3Eunclosed%20Hello%20world"))],
        enable_retry=False,
    )
    suite.eq(
        "R8.3-EncodedThink",
        "Translate rejects unclosed URL-encoded think block",
        out_r83_unclosed,
        "",
    )
    suite.eq(
        "R8.3-EncodedThink",
        "Rejected unclosed URL-encoded think block sets format error",
        vm.get_global("last_error"),
        "Model output failed subtitle format validation.",
    )

    r83_url_orig = "See https://example.com/?q=%3Ca%3E and go"
    r83_url_raw = "See https://example.com/?q=%3Ca%3E and%20go"
    out_r83_url, s_r83_url, d_r83_url = run_translate(
        vm,
        r83_url_orig,
        "French",
        "English",
        [(200, make_chat_json(r83_url_raw))],
        enable_retry=False,
    )
    suite.eq(
        "R8.3-EncodedThink",
        "Translate preserves %3C/%3E inside literal URL while decoding outside",
        out_r83_url,
        r83_url_orig,
    )
    suite.eq("R8.3-EncodedThink", "URL %3C/%3E preserve UTF8 langs", (s_r83_url, d_r83_url), ("UTF8", "UTF8"))

    # 2. R8.3-ColonSafeguard: consistent IsEnglishColonSafeguard for English colons
    out_r83_col1, s_r83_col1, d_r83_col1 = run_translate(
        vm,
        "翻译文本：你好",
        "Chinese",
        "English",
        [(200, make_chat_json("Translated text: Hello"))],
        enable_retry=False,
    )
    suite.eq(
        "R8.3-ColonSafeguard",
        "Preserves 'Translated text: Hello' when source has fullwidth colon",
        out_r83_col1,
        "Translated text: Hello",
    )
    suite.eq("R8.3-ColonSafeguard", "Translated text safeguard UTF8 langs", (s_r83_col1, d_r83_col1), ("UTF8", "UTF8"))

    out_r83_col2, s_r83_col2, d_r83_col2 = run_translate(
        vm,
        "这里是英文：你好",
        "Chinese",
        "English",
        [(200, make_chat_json("Here is the English: Hello"))],
        enable_retry=False,
    )
    suite.eq(
        "R8.3-ColonSafeguard",
        "Preserves 'Here is the English: Hello' when source has fullwidth colon",
        out_r83_col2,
        "Here is the English: Hello",
    )
    suite.eq("R8.3-ColonSafeguard", "Here is the English safeguard UTF8 langs", (s_r83_col2, d_r83_col2), ("UTF8", "UTF8"))

    out_r83_ctrl1, _, _ = run_translate(
        vm,
        "你好",
        "Chinese",
        "English",
        [(200, make_chat_json("Translated text: Hello"))],
        enable_retry=False,
    )
    suite.eq(
        "R8.3-ColonSafeguard",
        "Still strips 'Translated text: Hello' when source has no colon",
        out_r83_ctrl1,
        "Hello",
    )

    out_r83_ctrl2, _, _ = run_translate(
        vm,
        "你好",
        "Chinese",
        "English",
        [(200, make_chat_json("Here is the English: Hello"))],
        enable_retry=False,
    )
    suite.eq(
        "R8.3-ColonSafeguard",
        "Still strips 'Here is the English: Hello' when source has no colon",
        out_r83_ctrl2,
        "Hello",
    )

    # ------------------------------------------------------------------
    # Round 8.4 (R8.4) regression tests
    # ------------------------------------------------------------------

    # 1. R8.4-WinPath: multi-segment Windows paths and '>' left delimiter
    r84_winpath_cases = [
        r"C:\Users\Nina",
        r"D:\Movies\New\clip.mkv",
        r"C:\a\b\New",
        r"C:\a\Nb\Nc",
        r'Say: "C:\Users\Nina"',
        r"Path: C:\Users\Nina",
        r"file:C:\NewFolder",
        r"path=C:\NewFolder",
    ]
    for wp in r84_winpath_cases:
        wp_req, wp_parts, wp_toks, wp_ov = call_protect(wp)
        suite.check(
            "R8.4-WinPath",
            f"ProtectMarkup leaves multi-segment path intact: {wp}",
            wp_ov is False and wp_parts == [] and wp_toks == [] and wp_req == wp,
            f"req={wp_req!r}, parts={wp_parts!r}, toks={wp_toks!r}",
        )

    for wp_html, wp_parts_exp, wp_req_exp in [
        (r"<b>C:\New</b>", ["<b>", "</b>"], r"__POT_TAG_A__C:\New__POT_TAG_B__"),
        (r"<i>C:\Users\Nina</i>", ["<i>", "</i>"], r"__POT_TAG_A__C:\Users\Nina__POT_TAG_B__"),
        (r"a\NC:\NewFolder", [r"\N"], r"a__POT_TAG_A__C:\NewFolder"),
    ]:
        wp_req, wp_parts, wp_toks, wp_ov = call_protect(wp_html)
        suite.check(
            "R8.4-WinPath",
            f"ProtectMarkup preserves path alongside markup/\\N: {wp_html}",
            wp_ov is False and wp_parts == wp_parts_exp and wp_req == wp_req_exp,
            f"req={wp_req!r}, parts={wp_parts!r}, toks={wp_toks!r}",
        )
        tok_end_box = VarBox(-1)
        slash_pos = wp_html.rfind(r"\N")
        suite.eq(
            "R8.4-WinPath",
            f"IsWindowsPathTokenSpan recognizes path directly: {wp_html}",
            vm.call_func("IsWindowsPathTokenSpan", wp_html, slash_pos, tok_end_box),
            True,
        )

    # Standalone ASS \N must still be protected
    wp_sa_req, wp_sa_parts, wp_sa_toks, wp_sa_ov = call_protect(r"Line 1\NLine 2")
    suite.check(
        "R8.4-WinPath",
        "Standalone ASS \\N is still protected",
        wp_sa_ov is False
        and wp_sa_parts == [r"\N"]
        and wp_sa_toks == ["__POT_TAG_A__"]
        and wp_sa_req == "Line 1__POT_TAG_A__Line 2",
        f"req={wp_sa_req!r}, parts={wp_sa_parts!r}, toks={wp_sa_toks!r}",
    )

    # 2. R8.4-UrlBoundary: URL start boundary and percent-encoded delimiter endings
    r84_url_cases = [
        ("Visit%20https://example.com%20now", "English", "Visit https://example.com now", "Visit https://example.com now"),
        ("See%20https://a.com%20Hello%2C%20world%21", "English", "See https://a.com Hello, world!", "See https://a.com Hello, world!"),
        ("(see%20https://a.com/foo%29%20bar", "English", "(see https://a.com/foo) bar", "(see https://a.com/foo) bar"),
        ("%3Cthink%3Esee%20https://example.com%3C/think%3E%20Hello", "English", "Hello", "Hello"),
        (
            "Visitez https://example.com/my%20file.pdf?a=1%26b=2 et%20demain",
            "French",
            "Visit https://example.com/my%20file.pdf?a=1%26b=2 and tomorrow",
            "Visitez https://example.com/my%20file.pdf?a=1%26b=2 et demain",
        ),
        (
            "See https://example.com/?q=%3Ca%3E and%20go",
            "English",
            "See https://example.com/?q=%3Ca%3E and go",
            "See https://example.com/?q=%3Ca%3E and go",
        ),
        (
            "<i>https://example.com/a%20b</i> Hello",
            "English",
            "<i>https://example.com/a%20b</i> Hello",
            "<i>https://example.com/a%20b</i> Hello",
        ),
    ]
    for raw_in, dst_lang, orig_in, expected_out in r84_url_cases:
        vm.reset()
        actual = vm.call_func("CleanTranslatedText", raw_in, dst_lang, orig_in)
        suite.eq(
            "R8.4-UrlBoundary",
            f"CleanTranslatedText handles URL boundary: {raw_in}",
            actual,
            expected_out,
        )
    suite.eq(
        "R8.4-UrlBoundary",
        "Non-boundary myhttp:// is not treated as HTTP URL in StripHttpUrls",
        vm.call_func("StripHttpUrls", "myhttp://example.com%20now"),
        "myhttp://example.com%20now",
    )
    suite.eq(
        "R8.4-UrlBoundary",
        "Non-boundary myhttp:// decodes escapes normally",
        vm.call_func("DecodeCommonUrlEscapesOutsideUrls", "myhttp://example.com%20now"),
        "myhttp://example.com now",
    )

    # 3. R8.4-SinglePercent20: detect right-letter-adjacent & bridged-digit %20 without Turkish FPs
    r84_p20_tp_cases = [
        ("%20Hello", "Hello", "Hello"),
        ('"%20Hello"', '"Hello"', '" Hello"'),
        ("—%20Wait", "—Wait", "— Wait"),
        ("[%20Hello]", "[Hello]", "[ Hello]"),
        (" %20World", " World", "World"),
        ("Hello!%20123", "Hello! 123", "Hello! 123"),
    ]
    for raw_in, orig_in, expected_clean in r84_p20_tp_cases:
        vm.reset()
        suite.eq(
            "R8.4-SinglePercent20",
            f"IsLikelyUrlEncodedOutput True: {raw_in!r}",
            vm.call_func("IsLikelyUrlEncodedOutput", raw_in, orig_in),
            True,
        )
        suite.eq(
            "R8.4-SinglePercent20",
            f"CleanTranslatedText decodes: {raw_in!r}",
            vm.call_func("CleanTranslatedText", raw_in, "English", orig_in),
            expected_clean,
        )

    r84_p20_fp_cases = [
        ("%20 indirim", "20% discount"),
        ("%200.", "200%."),
        ("%20.", "20%."),
        ("%20'si", "20% of it"),
        ("%20-%20", "20%-20%"),
        ("%20 ila %27", "20% to 27%"),
    ]
    for tr_out, tr_orig in r84_p20_fp_cases:
        vm.reset()
        suite.eq(
            "R8.4-SinglePercent20",
            f"Turkish FP IsLikelyUrlEncodedOutput False: {tr_out!r}",
            vm.call_func("IsLikelyUrlEncodedOutput", tr_out, tr_orig),
            False,
        )
        suite.eq(
            "R8.4-SinglePercent20",
            f"Turkish FP CleanTranslatedText preserves verbatim: {tr_out!r}",
            vm.call_func("CleanTranslatedText", tr_out, "Turkish", tr_orig),
            tr_out,
        )

    # 4. R8.4-RedactEscapedQuote: single-backslash escapes inside escaped-quote values
    r84_redact_cases = [
        (r'{\"token\": \"abc\nsecret123\", \"ok\": 1}', r'{\"token\": \"[REDACTED]\", \"ok\": 1}'),
        (r'{\"token\": \"abc\'secret123\", \"ok\": 1}', r'{\"token\": \"[REDACTED]\", \"ok\": 1}'),
        (r'{\"token\": \"abc\u0041secret\", \"ok\": 1}', r'{\"token\": \"[REDACTED]\", \"ok\": 1}'),
        (r'{\"token\": \"abc\tsecret\", \"ok\": 1}', r'{\"token\": \"[REDACTED]\", \"ok\": 1}'),
    ]
    for inp, expected_red in r84_redact_cases:
        vm.reset()
        red1 = vm.call_func("RedactSecrets", inp)
        red2 = vm.call_func("RedactSecrets", red1)
        suite.eq(
            "R8.4-RedactEscapedQuote",
            f"Redacts escaped-quote value cleanly: {inp}",
            red1,
            expected_red,
        )
        suite.eq(
            "R8.4-RedactEscapedQuote",
            f"Idempotent redaction: {inp}",
            red2,
            red1,
        )

    # ------------------------------------------------------------------
    # Round 8.5 (R8.5) regression tests
    # ------------------------------------------------------------------

    # 1. R8.5-WinPathTokEnd: stop tokEnd at markup/field delimiters so trailing \N is protected
    for wp_html, wp_parts_exp, wp_req_exp in [
        (
            r"<b>C:\New</b>Hello\NWorld",
            ["<b>", "</b>", r"\N"],
            r"__POT_TAG_A__C:\New__POT_TAG_B__Hello__POT_TAG_C__World",
        ),
        (
            r"<b>C:\New</b>\Next",
            ["<b>", "</b>", r"\N"],
            r"__POT_TAG_A__C:\New__POT_TAG_B____POT_TAG_C__ext",
        ),
        (
            r"<i>C:\New</i>\Next",
            ["<i>", "</i>", r"\N"],
            r"__POT_TAG_A__C:\New__POT_TAG_B____POT_TAG_C__ext",
        ),
    ]:
        wp_req, wp_parts, wp_toks, wp_ov = call_protect(wp_html)
        suite.check(
            "R8.5-WinPathTokEnd",
            f"ProtectMarkup protects trailing \\N without splitting C:\\New: {wp_html}",
            wp_ov is False and wp_parts == wp_parts_exp and wp_req == wp_req_exp,
            f"req={wp_req!r}, parts={wp_parts!r}, toks={wp_toks!r}",
        )

    # 2. R8.5-RedactOddBackslash: odd bsCount >= 3 non-quote escapes in escaped-quote values
    r85_redact_cases = [
        (r'{"error":"api_key=\"sk-123\\\tdef\""}', r'{"error":"api_key=\"[REDACTED]\""}'),
        (r'{"error":"api_key=\"sk-123\\\u0020def\""}', r'{"error":"api_key=\"[REDACTED]\""}'),
        (r'{"error":"Bearer \"sk-123\\\u0020def\""}', r'{"error":"Bearer \"[REDACTED]\""}'),
    ]
    for inp, expected_red in r85_redact_cases:
        vm.reset()
        red1 = vm.call_func("RedactSecrets", inp)
        red2 = vm.call_func("RedactSecrets", red1)
        suite.eq(
            "R8.5-RedactOddBackslash",
            f"Redacts odd-backslash escaped value cleanly: {inp}",
            red1,
            expected_red,
        )
        suite.eq(
            "R8.5-RedactOddBackslash",
            f"Idempotent redaction: {inp}",
            red2,
            red1,
        )

    # 3. R8.5-UrlPathEscapes: preserve path/query escapes & recognize %3a/%3d URL starts
    vm.reset()
    suite.eq(
        "R8.5-UrlPathEscapes",
        "Preserves %27 and %20 inside URL path",
        vm.call_func("DecodeCommonUrlEscapesOutsideUrls", "https://example.com/it%27s%20ok"),
        "https://example.com/it%27s%20ok",
    )
    vm.reset()
    suite.eq(
        "R8.5-UrlPathEscapes",
        "Preserves %29%20b inside URL path when no unclosed '(' precedes URL",
        vm.call_func("IsLikelyUrlEncodedOutput", "Link: https://example.com/a%29%20b", "Link"),
        False,
    )
    vm.reset()
    suite.eq(
        "R8.5-UrlPathEscapes",
        "Preserves %5d%20b inside URL path when no unclosed '[' precedes URL",
        vm.call_func("IsLikelyUrlEncodedOutput", "Link: https://example.com/a%5d%20b", "Link"),
        False,
    )
    vm.reset()
    suite.eq(
        "R8.5-UrlPathEscapes",
        "Recognizes URL start after %3D",
        vm.call_func("IsLikelyUrlEncodedOutput", "url%3Dhttp://example.com/a%20b", "check"),
        False,
    )
    vm.reset()
    suite.eq(
        "R8.5-UrlPathEscapes",
        "Recognizes URL start after %3A",
        vm.call_func("IsLikelyUrlEncodedOutput", "see%3Ahttps://example.com/a%20b", "check"),
        False,
    )
    vm.reset()
    suite.eq(
        "R8.5-UrlPathEscapes",
        "Still stops at %29 when unclosed '(' precedes URL",
        vm.call_func("DecodeCommonUrlEscapesOutsideUrls", "(see%20https://a.com/foo%29%20bar"),
        "(see https://a.com/foo) bar",
    )

    # Round 8.6: closing delimiters on Windows path tokEnd + percent-encoded quote/bracket URL openers
    for r86_label, r86_in, r86_expected_pos in [
        ("(C:\\New)Hello\\NWorld", "(C:\\New)Hello\\NWorld", 13),
        ("[C:\\New]Hello\\NWorld", "[C:\\New]Hello\\NWorld", 13),
        ("{C:\\New}Hello\\NWorld", "{C:\\New}Hello\\NWorld", 13),
        ("C:\\New/Hello\\NWorld", "C:\\New/Hello\\NWorld", 12),
    ]:
        vm.reset()
        suite.eq(
            "R8.6-WinPathTokEnd",
            f"FindAssEscapeStart protects trailing \\N after closing delimiter: {r86_label}",
            vm.call_func("FindAssEscapeStart", r86_in, 0, False),
            r86_expected_pos,
        )

    for r86_u_label, r86_u_in in [
        ("%22https://a.com/foo%22%20%E2%80%AEsecret", "%22https://a.com/foo%22%20%E2%80%AEsecret"),
        ("%27https://a.com/foo%27%20%E2%80%AEsecret", "%27https://a.com/foo%27%20%E2%80%AEsecret"),
        ("href=%22https://a.com/path%22%20%20world", "href=%22https://a.com/path%22%20%20world"),
        ("%28https://a.com/foo%29%20%E2%80%AEsecret", "%28https://a.com/foo%29%20%E2%80%AEsecret"),
        ("%5bhttps://a.com/foo%5d%20%E2%80%AEsecret", "%5bhttps://a.com/foo%5d%20%E2%80%AEsecret"),
        ("%28https://a.com/foo%29%20bar", "%28https://a.com/foo%29%20bar"),
        ("%28see%20https://a.com/foo%29%20%E2%80%AEsecret", "%28see%20https://a.com/foo%29%20%E2%80%AEsecret"),
    ]:
        vm.reset()
        suite.eq(
            "R8.6-UrlEncodedOpeners",
            f"ContainsUrlEncodedToken detects trailing escapes after percent-quoted/bracketed URL: {r86_u_label}",
            vm.call_func("ContainsUrlEncodedToken", r86_u_in, ""),
            True,
        )

    vm.reset()
    suite.eq(
        "R8.6-UrlEncodedOpeners",
        "DecodeCommonUrlEscapesOutsideUrls decodes outside %22-quoted URL while keeping URL intact",
        vm.call_func("DecodeCommonUrlEscapesOutsideUrls", "%22https://a.com/my%20file%22%20bar"),
        '"https://a.com/my%20file" bar',
    )
    vm.reset()
    suite.eq(
        "R8.6-UrlEncodedOpeners",
        "DecodeCommonUrlEscapesOutsideUrls decodes outside %28-bracketed URL while keeping URL intact",
        vm.call_func("DecodeCommonUrlEscapesOutsideUrls", "%28https://a.com/my%20file%29%20bar"),
        "(https://a.com/my%20file) bar",
    )
    vm.reset()
    suite.eq(
        "R8.6-UrlEncodedOpeners",
        "DecodeCommonUrlEscapesOutsideUrls decodes outside %5b-bracketed URL while keeping URL intact",
        vm.call_func("DecodeCommonUrlEscapesOutsideUrls", "%5bhttps://a.com/my%20file%5d%20bar"),
        "[https://a.com/my%20file] bar",
    )

    # Ensure every opened HTTP handle was closed
    unclosed = [r.url for r in vm.http_calls if not r.closed]
    suite.check("PartB-HTTP", "All opened HTTP handles closed", len(unclosed) == 0, f"unclosed={unclosed}")


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")

    suite = Suite()
    program, _ = run_part_a(suite)
    if program is not None:
        run_part_b(suite, program)

    passed = sum(1 for r in suite.results if r.passed)
    failed = sum(1 for r in suite.results if not r.passed)

    if failed > 0:
        print("=== FAILURES ===")
        for r in suite.results:
            if not r.passed:
                print(f"FAIL [{r.group}] {r.name}: {r.detail}")
        print()

    print(f"PASSED: {passed}, FAILED: {failed}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
