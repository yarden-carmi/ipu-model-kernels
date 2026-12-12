{# The heads view is contiguous in B,M,K order, despite its stored rank-3
   shape. Read its flat K windows directly and reduce each into an N lane. #}
{% macro dot(next) %}
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.width }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.width }}.H ; INC LR9 1 ;
    {% if next %}LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR8 1 ; BLT.S LR9 LR11 columns ;{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.heads }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR12 {{ cr.s0_k }} ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 128 ; DEC LR4 1 ; SET LR11 {{ cr.last_col }} ;;
    DEC LR11 2 ;;
head:
    SET LR6 CR0 ;;
row:
    SET LR8 LR2 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    DEC LR9 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR8 1 ; BEQ {{ cr.last_col }} CR0 last ;;
columns:
    {{ dot(true) }}
last:
    {{ dot(false) }}
    LD.MULT R1 LR6 {{ cr.bias }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ cr.width }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% if s0_k == 64 %}
    INC.MODP2 LR5 LR12 7 ; BEQ LR5 CR0 advance ;;
{% endif %}
    INC LR1 1 ;;
advance:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.s0_m }} row ;;
    SET LR2 LR8 ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    HALT ;;
