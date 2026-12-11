{% set chunks = (k + 127) // 128 %}
{% set width = out0_d3 %}
{% set slots = [4, 128 // width] | min %}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro number(r, n) %}
    SET {{ r }} CR0 ;;
{% for bit in range(n.bit_length()-1,-1,-1) %}
{% if not loop.first %}    ADD {{ r }} {{ r }} {{ r }} ;;{% endif %}
{% if (n // 2**bit) % 2 %}    INC {{ r }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endmacro %}
{% macro segment(tag, limit, seeded=false) %}
{# Keep all short-K input chunks resident for the whole head segment. #}
{% if chunks <= 4 %}
{% if not seeded %}
    SET LR14 LR4 ; SET LR10 CR0 ; SET LR7 LR5 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
{% endif %}
{% for c in range(1, chunks) %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR{{ c }} ; INC LR14 1 ;;
{% endfor %}
    INC LR10 {{ limit }} ; LD.MULT R0 LR5 {{ cr.w }} ;;
{% else %}
    {{ number('LR10', limit) }}
    SET LR7 LR5 ; LD.MULT R0 LR5 {{ cr.w }} ;;
{% endif %}
{{ tag }}_dot:
{% if chunks <= 4 %}
{% for c in range(chunks) %}
    MULT.RC.VV LR{{ c }} R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM{% if loop.first and not bias %}.FIRST{% endif %} LR9 {{ f }} ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1{% if loop.first %} ; INC LR9 1{% endif %}{% if loop.last and not loop.first %} ; BLT.S LR9 LR10 {{ tag }}_dot{% endif %} ;;
{% endfor %}
{% if chunks == 1 %}
    BLT.S LR9 LR10 {{ tag }}_dot ;;
{% endif %}
{% else %}
    SET LR14 LR4 ; SET LR1 {{ cr.chunks }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
{% if not bias %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR9 {{ f }} ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; INC LR14 1 ;;
{% endif %}
{{ tag }}_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR9 {{ f }} ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ; DEC LR1 1 ; BEQ LR1 CR1 {{ tag }}_check ;;
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; INC LR14 1 ; B {{ tag }}_chunk ;;
{{ tag }}_check:
    BLT.S LR9 LR10 {{ tag }}_dot ;;
{% endif %}
{# The logical head stride is in flattened GEMM elements. Apply its
   quotient to the input row and its remainder to the weight cursor. #}
    ADD LR5 LR7 {{ cr.head_w }} ; ADD LR4 LR4 {{ cr.head_x }} ;;
{% if (out0_d2 * width) % n %}
    BLT.S LR5 {{ cr.weight_end }} {{ tag }}_next ;;
    SUB LR5 LR5 {{ cr.weight_end }} ; ADD LR4 LR4 {{ cr.input_width }} ;;
{{ tag }}_next:
{% endif %}
{% endmacro %}
{% macro group(tag, heads, ds) %}
{% for start in range(0, heads, slots) %}
    SET LR9 CR0{% if bias %} ; ADD LR11 LR5 LR5{% endif %} ;;
{% if bias %}
    LD.MULT R0 LR11 {{ cr.b }} ; DEC LR9 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.b }} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if chunks <= 4 %} ; SET LR14 LR4 ; SET LR10 CR0 ; SET LR7 LR5 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0{% endif %} ;;
{% else %}
    DEC LR9 1 ;;
{% endif %}
{% for lane_head in range([slots, heads - start] | min) %}
    {{ segment(tag ~ '_' ~ start ~ '_' ~ lane_head, (lane_head + 1) * width - 1, bias and lane_head == 0) }}
{% endfor %}
    {{ store(ds if heads - start < slots or slots * width < 128 else f) }}
{% endfor %}
{% for pad in range((4 + slots - 1) // slots - (heads + slots - 1) // slots) %}
    {{ store(cr.full ~ '.H') }}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;;
    DEC LR6 1 ; SET LR13 {{ cr.tokens }} ;;
{% for c in range(1, chunks if chunks <= 4 else 1) %}
    SET LR{{ c }} LR{{ c - 1 }} ;;
    INC LR{{ c }} 128 ;;
{% endfor %}
token:
    SET LR4 LR8 ; SET LR5 LR12 ;;
{% set groups = (out0_d1 + 3) // 4 %}
{% if groups == 2 %}
    {{ group('regular', 4, cr.tails ~ '.L') }}
{% elif groups > 2 %}
    {{ number('LR15', groups - 1) }}
regular_group:
    {{ group('regular', 4, cr.tails ~ '.L') }}
    DEC LR15 1 ; BNE LR15 CR1 regular_group ;;
{% endif %}
    {{ group('edge', (out0_d1 - 1) % 4 + 1, cr.tails ~ '.H') }}
{% if width * chunks < 256 %}
    INC LR12 {{ width * chunks }} ;;
{% else %}
    {{ number('LR11', width * chunks) }}
    ADD LR12 LR12 LR11 ;;
{% endif %}
    BLT.S LR12 {{ cr.weight_end }} next_token ;;
    SUB LR12 LR12 {{ cr.weight_end }} ; ADD LR8 LR8 {{ cr.input_width }} ;;
next_token:
    DEC LR13 1 ; BNE LR13 CR1 token ;;
    HALT ;;
