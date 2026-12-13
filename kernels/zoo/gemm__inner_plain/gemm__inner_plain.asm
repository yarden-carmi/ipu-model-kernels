{# R0 holds 128 consecutive K scalars; the cyclic slot streams N vectors. #}
{% macro load() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}
MULT.RC.VE LR0 {{scalar}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{{'.FIRST' if first else ''}}
{%- endmacro %}
{% macro chunk(label, width, limit, repeat=false) %}
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; SET LR3 LR7 ;;
    {{load()}} ;;
{% if width > 1 %}
{{label}}:
    {{mac('LR3')}} ; INC LR3 1 ; {{load()}} ; BLT.S LR3 {{limit}} {{label}} ;;
{% endif %}
    {{mac('LR3')}} ; INC LR3 1{% if repeat %} ; DEC LR6 1 ; BNE LR6 CR1 next_chunk{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    LD.MULT R0 LR1 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR7 CR0 ; SET LR10 {{cr.s0_m}} ;;
    DEC LR7 1 ; DEC LR8 1 ;;
row:
    SET LR4 LR7 ; SET LR5 {{cr.tiles}} ;;
tile:
    {{load()}} ; SET LR2 LR8 ;;
    {{mac('CR1', true)}} ;;
{% if s0_k // 128 %}
    SET LR6 {{cr.full_chunks}} ;;
next_chunk:
    {{chunk('lane', 128, cr.full_limit, true)}}
{% endif %}
{% if s0_k % 128 %}
    {{chunk('tail_lane', s0_k % 128, cr.tail_limit)}}
{% endif %}
    DEC LR5 1 ;;
{% if s0_n % 128 %}
    BEQ LR5 CR0 last_tile ;;
    {{store(cr.full)}}
    B tile ;;
last_tile:
    {{store(cr.tail)}}
{% else %}
    {{store(cr.full)}}
    BNE LR5 CR0 tile ;;
{% endif %}
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
