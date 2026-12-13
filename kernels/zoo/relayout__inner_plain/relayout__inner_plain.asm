{# Gather a column into each output row. #}
{% macro tile(count, ds, label) %}
    SET LR4 LR3 ; SET LR5 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    DEC LR5 1 ;;
{{label}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR4 LR4 {{cr.stride}} ; INC LR5 1 ; INC LR13 1 ; BLT.S LR13 {{count}} {{label}} ; LD.MULT R0 LR4 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; ADD LR3 LR3 {{cr.tilestride}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR7 CR0 ; INC LR11 128 ; INC LR12 127 ;;
batch:
    SET LR8 LR1 ; SET LR6 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR3 LR8 ;;
{% if in0_d1 > 128 %}
    SET LR10 CR0 ;;
tiles:
    {{tile('LR12', cr.full, 'fullrow')}}
    INC LR10 1 ; BLT.S LR10 {{cr.tiles}} tiles ;;
{% endif %}
    {{tile(cr.tailcount, cr.tail, 'lastrow')}}
    INC LR6 1 ; INC LR9 1 ;;
    BLT.S LR6 LR11 nocarry ;;
    SET LR6 CR0 ; INC LR8 1 ;;
nocarry:
    BLT.S LR9 {{cr.channels}} channel ;;
    ADD LR1 LR1 {{cr.batchstride}} ; INC LR7 1 ; BLT.S LR7 {{cr.batches}} batch ;;
    HALT ;;
