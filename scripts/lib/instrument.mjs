// EN: Line-preserving coverage instrumenter for the plugin's QML/JS sources.
//     QML has no coverage tooling, so the test runner works on an instrumented
//     copy: every function, signal handler, binding block and JS control-flow
//     block gets a `Cov__.hit("<kind>:<file>:<line>")` probe appended to the
//     line that opens it.  Line numbers stay identical to the real sources.
// PT-BR: Instrumentador de cobertura que preserva linhas. O QML não tem
//     ferramenta de cobertura, então os testes rodam sobre uma cópia
//     instrumentada: cada função, handler de sinal, bloco de binding e bloco
//     de controle de fluxo recebe uma sonda `Cov__.hit(...)` na linha que o
//     abre. Os números de linha continuam idênticos aos dos fontes reais.

export const COVERAGE_MARKER = "@@COV ";

// Probe kinds / Tipos de sonda:
//   F = named function        H = signal handler
//   P = binding block         B = control-flow block or callback
export const KIND_LABELS = { F: "functions", H: "handlers", P: "bindings", B: "blocks" };

// EN: Shared hit store. Each id is logged once per engine; the runner collects
//     the markers from the test output, so no file I/O is needed from QML.
// PT-BR: Armazena os acertos. Cada id é logado uma vez por engine; o runner
//     coleta os marcadores da saída dos testes, sem I/O de arquivo no QML.
export const COVERAGE_STORE_SOURCE = `.pragma library

var seen = {};

function hit(id) {
    if (seen[id]) {
        return;
    }
    seen[id] = true;
    console.log("${COVERAGE_MARKER}" + id);
}
`;

const QML_OBJECT = /^\s*(?:[\w. ]+: )?(?:component \w+: )?[A-Z][\w.]*(?: on [\w.]+)? \{$/;
const FUNCTION_DECL = /^\s*function (\w+)\(.*\) \{$/;
const HANDLER_NAME = String.raw`(?:\w+\.)*on[A-Z]\w*`;
const HANDLER_BLOCK = new RegExp(String.raw`^\s*${HANDLER_NAME}: \{$`);
const HANDLER_INLINE = new RegExp(String.raw`^(\s*)(${HANDLER_NAME}): (.+)$`);
const BINDING_BLOCK = /^\s*(?:(?:readonly|required|default) )*(?:property \S+ )?[a-z][\w.]*: \{$/;
const JS_BLOCK = /(?:\)|\belse|\btry|=>) \{$/;
const ARROW_EXPRESSION = /^(\(?[\w, ]*\)?) => (.+)$/;
const TEMPLATE_OPEN = /= `$/;
const TEMPLATE_CLOSE = /^\s*`;$/;

function braceDelta(line) {
    let delta = 0;
    for (const ch of line) {
        if (ch === "{") {
            delta += 1;
        } else if (ch === "}") {
            delta -= 1;
        }
    }
    return delta;
}

// Returns { source, probes: [{ id, kind, line, text }] }.
export function instrument(source, fileName, { language }) {
    const lines = source.split("\n");
    const probes = [];
    // EN: Context stack: "qml" inside an object declaration, "js" inside code.
    // PT-BR: Pilha de contexto: "qml" em declaração de objeto, "js" em código.
    const stack = [];
    const top = () => (stack.length ? stack[stack.length - 1] : language);
    let inTemplate = false;
    let importDone = false;

    const probe = (kind, index) => {
        const id = `${kind}:${fileName}:${index + 1}`;
        probes.push({ id, kind, line: index + 1, text: lines[index].trim() });
        return `Cov__.hit("${id}");`;
    };

    const output = lines.map((line, index) => {
        if (inTemplate) {
            if (TEMPLATE_CLOSE.test(line)) {
                inTemplate = false;
            }
            return line;
        }

        const context = top();
        const delta = braceDelta(line);
        let result = line;
        let pushed = null;

        if (language === "js" && !importDone && line.trim() === "" && index > 0) {
            // First blank line after the `.pragma library` header.
            importDone = true;
            result = `.import "__cov.js" as Cov__`;
        } else if (language === "qml" && !importDone && /^import /.test(line)) {
            const next = lines[index + 1] || "";
            if (!/^import /.test(next)) {
                importDone = true;
                result = `${line}; import "__cov.js" as Cov__`;
            }
        } else if (FUNCTION_DECL.test(line) && (context === "qml" || language === "js")) {
            result = `${line} ${probe("F", index)}`;
            pushed = "js";
        } else if (context === "qml" && HANDLER_BLOCK.test(line)) {
            result = `${line} ${probe("H", index)}`;
            pushed = "js";
        } else if (context === "qml" && HANDLER_INLINE.test(line) && !line.trimEnd().endsWith("{")) {
            const [, indent, name, expression] = line.match(HANDLER_INLINE);
            if (delta !== 0) {
                throw new Error(`${fileName}:${index + 1}: multi-line inline handler is not supported by the instrumenter`);
            }
            const arrow = expression.match(ARROW_EXPRESSION);
            result = arrow
                ? `${indent}${name}: ${arrow[1]} => { ${probe("H", index)} ${arrow[2]}; }`
                : `${indent}${name}: { ${probe("H", index)} ${expression}; }`;
        } else if (context === "qml" && BINDING_BLOCK.test(line)) {
            result = `${line} ${probe("P", index)}`;
            pushed = "js";
        } else if (context === "js" && JS_BLOCK.test(line)) {
            result = `${line} ${probe("B", index)}`;
            pushed = "js";
        }

        if (TEMPLATE_OPEN.test(line)) {
            inTemplate = true;
            return result;
        }

        if (delta > 0) {
            const kind = pushed || (QML_OBJECT.test(line) ? "qml" : "js");
            for (let i = 0; i < delta; i++) {
                stack.push(kind);
            }
        } else if (delta < 0) {
            for (let i = 0; i < -delta; i++) {
                if (!stack.length) {
                    throw new Error(`${fileName}:${index + 1}: unbalanced closing brace`);
                }
                stack.pop();
            }
        }
        return result;
    });

    if (stack.length || inTemplate) {
        throw new Error(`${fileName}: instrumenter finished with an unbalanced context`);
    }
    if (!importDone) {
        throw new Error(`${fileName}: no place found for the coverage import`);
    }

    return { source: output.join("\n"), probes };
}
