{# Identical neighbour layouts: stream their rows directly. #}
{% macro copy(ds, end='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ; {{end}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{cr.in0}} LR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
row:
{% if in0_d2 > 128 %}
{% if (in0_d2 - 1) // 128 <= 32 %}
{% for i in range((in0_d2 - 1) // 128) %}
    {{copy(cr.full)}}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunk:
    {{copy(cr.full, 'INC LR4 1 ; BLT.S LR4 ' ~ cr.chunks ~ ' chunk')}}
{% endif %}
{% endif %}
    {{copy(cr.tail_ds)}}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.zero}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.rows}} row ;;
    HALT ;;
