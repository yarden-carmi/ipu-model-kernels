{# Gather one spatial column across channels; neighbouring layouts require the transpose. #}
{% macro tile(count, ds, label, n=0) %}
    SET LR4 LR3 ; SET LR5 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    DEC LR5 1 ;;
{% if n and n <= 32 %}
{% for i in range(n) %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR4 LR4 {{cr.stride}} ; INC LR5 1 ; LD.MULT R0 LR4 {{cr.in0}} ;;
{% endfor %}
{% else %}
{{label}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR4 LR4 {{cr.stride}} ; INC LR5 1 ; INC LR13 1 ; BLT.S LR13 {{count}} {{label}} ; LD.MULT R0 LR4 {{cr.in0}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; ADD LR3 LR3 {{cr.tilestride}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR7 CR0 ;;
batch:
    SET LR11 LR1 ; SET LR12 CR0 ;;
height:
    SET LR8 LR11 ; SET LR6 CR0 ; SET LR9 CR0 ;;
column:
    SET LR3 LR8 ;;
{% if in0_d1 > 128 %}
    SET LR10 CR0 ;;
tiles:
    {{tile(cr.tiles ~ '.L', cr.full, 'fullrow')}}
    INC LR10 1 ; BLT.S LR10 {{cr.tiles}}.H tiles ;;
{% endif %}
    {{tile(cr.tailcount, cr.tail, 'lastrow', (in0_d1 - 1) % 128 + 1)}}
    INC LR6 1 ; INC LR9 1 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    BLT.S LR6 LR10 nocarry ;;
    SET LR6 CR0 ; INC LR8 1 ;;
nocarry:
    BLT.S LR9 {{cr.width}} column ;;
    ADD LR11 LR11 LR15 ; INC LR12 1 ; BLT.S LR12 LR14 height ;;
    ADD LR1 LR1 {{cr.batchstride}} ; INC LR7 1 ; BLT.S LR7 {{cr.batches}} batch ;;
    HALT ;;
