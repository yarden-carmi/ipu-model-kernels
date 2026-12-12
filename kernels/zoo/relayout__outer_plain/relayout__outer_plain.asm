{% set chunks = (in0_d2 + 127) // 128 %}
{% macro row(ds, extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; {{extra}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    SET LR4 CR0 ; DEC LR2 1 ;;
{% if chunks == 1 %}
linear:
    {{ row(cr.out_tail, 'INC LR4 1 ; BLT.S LR4 ' ~ cr.linear_bound ~ ' linear') }}
{% else %}
plane:
    SET LR5 CR0 ;;
column:
{% if chunks > 1 %}
    SET LR6 CR0 ;;
chunk:
    {{ row(cr.full_ds, 'INC LR6 1 ; BLT.S LR6 ' ~ cr.chunk_count ~ ' chunk') }}
{% endif %}
    {{ row(cr.out_tail, 'INC LR5 1 ; BLT.S LR5 ' ~ cr.width ~ ' column') }}
    INC LR4 1 ; BLT.S LR4 {{cr.plane_total}} plane ;;
{% endif %}
    HALT ;;
