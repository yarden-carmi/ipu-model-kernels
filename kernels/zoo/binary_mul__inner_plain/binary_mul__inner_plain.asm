{# out[n,c,h,d] = in0 * in1; the lane dimension is d3 (chunks of 128, the last chunk padded with zero lanes); row order (n, c, h, chunk). The last chunk of each row group stores with the tail mask, so its padding lanes are written as zero. #}
{% macro row(ds, cnt, bnd, target, extra) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ; INC LR5 1 {{ extra }} ;;
    MULT.RC.VV LR0 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR3 1 ; BLT.S {{ cnt }} {{ bnd }} {{ target }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR6 CR0 ; DEC LR1 1 ; DEC LR2 1 ;;
    DEC LR3 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% if out0_d3 > 128 %}
loop:
{{ row(cr.full ~ '.L', 'LR6', cr.rowsfull, 'loop', '; INC LR6 1') }}
{{ row(cr.tailds ~ '.L', 'LR5', cr.ng, 'loop', '; SET LR6 CR0') }}
{% else %}
loop:
{{ row(cr.tailds ~ '.L', 'LR5', cr.ng, 'loop', '') }}
{% endif %}
    HALT ;;
