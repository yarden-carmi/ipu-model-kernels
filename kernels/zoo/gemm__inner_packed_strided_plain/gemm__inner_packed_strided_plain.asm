{# Stream one vector of weights per scalar in the merged storage view. #}
{% set f = cr.store_ds ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set prefix = in1_d2 // 128 %}
{% set reuse = in0_d3 == 64 and in1_d2 % 128 == 0 %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
{% if (value // 2**bit) % 2 %}    INC {{reg}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}
MULT.RC.VE LR0 {{scalar}} 0 LR0 {{f}} {{cr.qf_in0}}.L ; ACC.ADD{{'.FIRST' if first else ''}}
{%- endmacro %}
{% macro residual(first=false) %}
MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in1}}.L ; ACC.ADD{{'.FIRST' if first else ''}}
{%- endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{act}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR10
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
{% if prefix %}
    {{number('LR15', prefix)}}
    SET LR14 {{cr.tokens}} ; DEC LR1 1 ; DEC LR10 1 ;;
copy_token:
    SET LR6 LR15 ;;
copy_prefix:
    LD.MULT R0 LR1 {{cr.in1}} ; INC LR1 1 ;;
    {{residual(true)}} ; {{store(f)}} ; INC LR10 1 ; DEC LR6 1 ; BNE LR6 CR1 copy_prefix ;;
{% if in1_d2 % 128 %}
    INC LR1 1 ;;
{% endif %}
    ADD LR10 LR10 {{cr.tiles}} ; DEC LR14 1 ; BNE LR14 CR1 copy_token ;;
{% else %}
    SET LR15 CR0 ;;
{% endif %}
{% if in1_d2 % 128 %}
    SET LR1 LR15 ;;
{% endif %}
    SET LR8 CR0 ; SET LR5 {{cr.tiles}} ;;
    DEC LR8 1{% if reuse %} ; SET LR11 CR0{% endif %} ;;
{% if reuse %}
    DEC LR11 1 ;;
{% endif %}
tile:
    SET LR2 CR0 ; SET LR7 CR0{% if not reuse %} ; SET LR11 CR0{% endif %} ;;
    SET LR9 {{cr.in0_d2}} ; SET LR14 {{cr.tokens}} ; SET LR10 LR15 ;;
    SET LR12 CR0 ;;
    INC LR12 9 ;;
token:
    SET LR4 LR8 ; SET LR6 {{cr.in0_d1}} ;;
    {{load_weight()}} ;;
    {{mac('CR1', true)}} ; {{load_weight()}} ;;
chunk:
{% if reuse %}
    {# The next stored item can be the upper half of the row in R0. #}
    SET LR13 LR7 ; SUB LR3 LR7 CR1 ; BEQ LR2 LR11 cached ;;
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR11 LR2 ;;
cached:
    INC LR13 62 ;;
{% else %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR13 LR7 ; SET LR3 LR2 ;;
{% if in0_d3 > 1 %}
    INC LR13 {{in0_d3 - 1}} ;;
{% if 128 % in0_d3 %}
    BLT.S LR13 {{cr.lanes}}.L lanes_setup ;;
    LD.MULT R1 LR3 {{cr.in0}} ; INC LR3 1 ;;
lanes_setup:
{% endif %}
    DEC LR13 1 ; SUB LR3 LR7 CR1 ;;
{% else %}
    SUB LR3 LR7 CR1 ;;
{% endif %}
{% endif %}
lane:
    {{mac('LR3')}} ; INC LR3 1 ; {{load_weight()}}{% if in0_d3 > 1 %} ; BLT.S LR3 LR13 lane{% endif %} ;;
    DEC LR9 1 ; BEQ LR9 CR1 next_plane ;;
    DEC LR12 1 ; BEQ LR12 CR1 next_group ;;
    INC LR7 {{in0_d3}} ;;
    BLT.S LR7 {{cr.lanes}}.L chunk_done ;;
    SUB LR7 LR7 {{cr.lanes}}.L ; INC LR2 1 ; B chunk_done ;;
next_plane:
{% if reuse %}
    SET LR9 {{cr.in0_d2}} ; INC LR2 {{9 - ((in0_d2 - 1) % 9) // 2}} ; B reset_group ;;
next_group:
    INC LR2 5 ;;
reset_group:
    SET LR7 CR0 ; SET LR12 CR0 ;;
    INC LR12 9 ;;
{% else %}
    SET LR9 {{cr.in0_d2}} ;;
next_group:
    INC LR11 9 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    SET LR2 LR11 ; INC LR12 9 ;;
{% endif %}
chunk_done:
    DEC LR6 1 ; BNE LR6 CR1 chunk ;;
{% if in1_d2 % 128 %}
    BNE LR5 {{cr.tiles}} store_tile ;;
    LD.MULT R0 LR1 {{cr.in1}} ;;
    {{residual()}} ; ADD LR1 LR1 {{cr.lanes}}.H ;;
store_tile:
{% endif %}
{% if out0_d2 % 128 %}
    BEQ LR5 CR1 tail ;;
{% endif %}
    {{store(f)}} ; DEC LR14 1 ; BNE LR14 CR1 advance_token ;;
    B tile_done ;;
advance_token:
    ADD LR10 LR10 {{cr.out_stride}} ; B token ;;
{% if out0_d2 % 128 %}
tail:
    {{store(cr.store_ds ~ '.H')}} ; DEC LR14 1 ; BNE LR14 CR1 advance_token ;;
{% endif %}
tile_done:
    SET LR8 LR4 ; INC LR15 1 ; DEC LR5 1 ;;
    DEC LR8 1 ; BNE LR5 CR0 tile ;;
    HALT ;;
