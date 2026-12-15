{% macro load_coeff() %}LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}
MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro digits(scalar, first=false, advance=false, loop=false) %}
{{ load_coeff() }} ;;
{{ mac(scalar, first) }} ; {{ load_coeff() }}{% if advance %} ; INC LR3 1{% endif %} ;;
{{ mac(scalar) }} ; {{ load_coeff() }} ;;
{{ mac(scalar) }}{% if loop %} ; INC LR3 1 ; BLT.S LR3 LR7 aligned_lane{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.rows }} ; SET LR12 {{ cr.width }} ;;
    SET LR11 CR0 ; SET LR15 CR0 ; DEC LR12 1 ;;
    DEC LR11 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
{% if k % 128 == 0 and in0_d2 % 128 == 0 %}
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ;;
    {{ digits('CR1', true) }}
aligned_chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
    INC LR7 126 ;;
aligned_lane:
    {{ digits('LR3', loop=true) }}
    {{ digits('LR3') }}
    BNE LR9 CR0 aligned_chunk ;;
{% else %}
    SET LR2 LR8 ; SET LR7 LR15 ; SET LR9 LR14 ;;
    {{ digits('CR1', true) }}
    SET LR3 LR11 ;;
scalar:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR13 LR12 ; BNE LR7 {{ cr.block_last_row }} scalar_mac ;;
    SET LR13 {{ cr.block_last_lane }} ;;
scalar_mac:
    INC LR3 1 ;;
    {{ digits('LR3') }}
    DEC LR9 1 ; BLT.S LR3 LR13 scalar_next ;;
    INC LR2 1 ; INC LR7 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
    BLT.S {{ cr.block_last_row }} LR7 reset_block ;;
    B scalar_next ;;
reset_block:
    SET LR7 CR0 ;;
scalar_next:
    BNE LR9 CR0 scalar ;;
{% endif %}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
{% if k % 128 == 0 and in0_d2 % 128 == 0 %}
    ADD LR8 LR8 {{ cr.chunks }} ;;
{% else %}
    SET LR8 LR2 ; SET LR11 LR3 ; SET LR15 LR7 ;;
{% endif %}
    DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
