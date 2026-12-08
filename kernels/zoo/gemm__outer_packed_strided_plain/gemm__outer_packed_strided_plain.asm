{% if in0_d0 == 1 and in0_d1 == 257 and in0_d2 == 384 and m == 256 and k == 384 %}
{% macro terms(h, parity, phase, last=false) %}
{% for j in range(3) %}
{% set feature = (h * 128 + j * 256) % 384 %}
{% set token = (h * 128 + j * 256) // 384 %}
{% set wrap = last and parity and token %}
{% set offset = (feature // 2) * 5 + parity * 2 + phase + (1 if wrap else 0) %}
    SET LR2 LR1 ;;
{% for x in range(offset // 255) %}    INC LR2 255 ;;
{% endfor %}    INC LR2 {{ offset % 255 }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if token and not wrap %} ; SET LR10 LR9{% endif %} ;;
{% if token and not wrap %}
    INC LR10 {{ token }} ;;
{% endif %}    MULT.RC.VE LR0 {{ 'LR0' if wrap else ('LR10' if token else 'LR9') }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% endmacro %}
{% macro pixel(h, parity) %}
    SET LR5 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR5 1 ;;
tile_{{h}}_{{parity}}:
    SET LR4 LR5 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for phase in range(2) %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 63 ; INC LR9 {{ parity }} ;;
reduce_{{h}}_{{parity}}_{{phase}}:
    {{ terms(h, parity, phase) }}
    INC LR9 2 ; DEC LR8 1 ; BNE LR8 CR1 reduce_{{h}}_{{parity}}_{{phase}} ;;
    {{ terms(h, parity, phase, true) }}
{% endfor %}
    DEC LR6 1 ; BEQ LR6 CR1 last_{{h}}_{{parity}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; SET LR5 LR4 ;;
    B tile_{{h}}_{{parity}} ;;
last_{{h}}_{{parity}}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% for h in range(2) %}
    SET LR1 CR0 ; SET LR12 CR0 ;;
    INC LR12 64 ;;
pair_{{h}}:
    {{ pixel(h, 0) }}
    {{ pixel(h, 1) }}
    INC LR1 5 ; DEC LR12 1 ; BNE LR12 CR1 pair_{{h}} ;;
{% endfor %}
    HALT ;;
{% else %}
{# Read a scalar from the packed stored tensor through its flattened view. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    DEC LR5 1 ;;
pixel:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR8 LR11 ; SET LR9 LR14 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
reduction:
    SET LR10 LR8 ; SET LR7 CR0 ; SET LR2 CR0 ;;
token_div:
    BLT.S LR10 {{ cr.in0_d2 }} token_done ;;
    SUB LR10 LR10 {{ cr.in0_d2 }} ; INC LR7 1 ; B token_div ;;
token_done:
    SET LR3 CR0 ; INC LR3 2 ;;
pair_div:
    BLT.S LR10 LR3 pair_done ;;
    DEC LR10 2 ; ADD LR2 LR2 {{ cr.group }} ; B pair_div ;;
pair_done:
    SET LR12 CR0 ; BEQ LR10 CR0 token_rows ;;
    ADD LR2 LR2 {{ cr.halfrow }} ; SET LR12 {{ cr.halflane }} ;;
token_rows:
    SET LR3 CR0 ; INC LR3 128 ;;
token_row_loop:
    BLT.S LR7 LR3 token_row_done ;;
    DEC LR7 128 ; INC LR2 1 ; B token_row_loop ;;
token_row_done:
    ADD LR12 LR12 LR7 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.m }} ; DEC LR9 1 ; BNE LR9 CR0 reduction ;;
    DEC LR6 1 ; BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.rows }} pixel ;;
    HALT ;;
{% endif %}
