{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds ~ '.L' %}
{% macro tap(next, extra='') %}
{% for d in range(3) %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR4 1 {% if loop.first %}; INC LR5 1{% endif %}{% if d < 2 or next %}; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}{% if loop.last %}{{ extra }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro chunk(width, id, next) %}
    SET LR5 CR0 ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    DEC LR5 1 ;;
{% if width > 1 %}
{{ id }}_tap:
    {{ tap(true, ' ; BLT.S LR5 LR9 ' ~ id ~ '_tap') }}
{% endif %}
    {{ tap(next) }}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR2 1 ;;
row:
    SET LR4 CR0 ; SET LR8 {{ cr.tiles }} ;;
tile:
    SET LR6 LR2 ; LD.MULT R0 LR3 {{ cr.c }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for d in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR3 1 {% if not loop.last %}; LD.MULT R0 LR3 {{ cr.c }}{% endif %} ;;
{% endfor %}
{% if s0_k // 128 %}
    SET LR7 CR0 ; SET LR9 CR0 ;;
    INC LR7 {{ s0_k // 128 }} ; INC LR9 126 ;;
{% if s0_k // 128 > 1 %}
    DEC LR7 1 ;;
chunks:
    {{ chunk(128, 'interior', true) }}
    DEC LR7 1 ; BNE LR7 CR1 chunks ;;
{% endif %}
    {{ chunk(128, 'last_full', s0_k % 128 != 0) }}
{% endif %}
{% if s0_k % 128 %}
    SET LR9 CR0 ;;
{% if s0_k % 128 > 2 %}
    INC LR9 {{ s0_k % 128 - 2 }} ;;
{% endif %}
    {{ chunk(s0_k % 128, 'partial', false) }}
{% endif %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% if out0_d2 % 128 %}
    BEQ LR8 CR1 tail ;;
{% endif %}
    {{ store(full) }}
    INC LR1 1 ; DEC LR8 1 ; BNE LR8 CR1 tile ;;
{% if out0_d2 % 128 %}
    B advance ;;
tail:
    {{ store(cr.ds ~ '.H') }}
    INC LR1 1 ;;
advance:
{% endif %}
    ADD LR2 LR2 {{ cr.chunks }} ;;
    BLT.S {{ cr.last }} LR1 done ;;
    B row ;;
done:
    HALT ;;
