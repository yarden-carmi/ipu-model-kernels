{% macro row(ds, control, prefetch=false) %}
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if prefetch %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; DEC LR1 1 ;;
    DEC LR4 1 ;;
group:
    SET LR3 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; BEQ LR3 {{ cr.chunks_end }} tail ;;
    INC LR3 1 ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', 'INC LR1 1 ; INC LR3 1 ; BLT.S LR3 ' ~ cr.chunks_end ~ ' chunk', true) }}
tail:
    {{ row(cr.ds_pair ~ '.L', 'INC LR1 1 ; INC LR2 1 ; BLT.S LR2 ' ~ cr.groups_end ~ ' group') }}
    HALT ;;
