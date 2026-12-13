{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% if 0 < value <= 255 %}
    INC {{ reg }} {{ value }} ;;
{% elif value > 255 %}
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if (value // 2**bit) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% macro product(slot, ra) %}MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR2 {{ f }}{% endmacro %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro pair(ra, next_input=false, branch='') %}
    {{ product('LR0', ra) }} ; {{ weight() }}{% if next_input %} ; INC LR3 1{% endif %} ;;
    {{ product('LR0', ra) }}{% if next_input %} ; LD.MULT R0 LR3 {{ cr.in0 }}{% endif %}{{ branch }} ;;
{% endmacro %}
{% macro resident_dot(label) %}
    {{ weight() }} ; SET LR3 LR5 {% if chunks > 32 %}; SET LR8 {{ cr.streamed }}{% endif %} ;;
    {{ pair('R1', chunks > 1) }}
{% if chunks <= 32 %}
{% for j in range(chunks - 1) %}
    {{ weight() }} ;;
    {{ pair('R0', not loop.last) }}
{% endfor %}
{% else %}
{{ label }}_stream:
    {{ weight() }} ; DEC LR8 1 ; BEQ LR8 CR0 {{ label }}_last ;;
    {{ pair('R0', true, ' ; B ' ~ label ~ '_stream') }}
{{ label }}_last:
    {{ pair('R0') }}
{% endif %}
{% endmacro %}
{% macro dot_tile(label, count, ds) %}
    {{ number('LR11', count - 1) }}
    SET LR2 CR0 ; SET LR8 CR0 ;;
{% if bias %}
    LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
{% endif %}
{{ label }}_feature:
    {{ resident_dot(label) }}
    INC LR2 1 ; BLT.S LR2 LR11 {{ label }}_feature ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    {{ number('LR9', m) }}
gemm_row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; DEC LR6 1 ;;
    {# Keep the first K chunk live across every output feature of this row. #}
    LD.MULT R1 LR5 {{ cr.in0 }} ;;
{% if n // 128 %}
    {{ number('LR10', n // 128) }}
gemm_tile:
    {{ dot_tile('full', 128, f) }}
    DEC LR10 1 ; BNE LR10 CR1 gemm_tile ;;
{% endif %}
{% if n % 128 %}
    {{ dot_tile('tail', n % 128, cr.tail ~ '.L') }}
{% endif %}
    ADD LR5 LR5 {{ cr.chunks }} ; DEC LR9 1 ; BNE LR9 CR1 gemm_row ;;
    HALT ;;
