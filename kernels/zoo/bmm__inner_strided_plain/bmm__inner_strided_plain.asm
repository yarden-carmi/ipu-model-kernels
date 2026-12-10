{# Each key-feature row provides all output columns for one MAC. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 128 ;;
head:
    SET LR6 LR1 ; SET LR7 CR0 ;;
query:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR8 LR3 ; SET LR9 LR2 ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR8 1 {% if s0_k > 1 %}; DEC LR9 1 {% endif %} ;;
{% if s0_k > 1 %}
    {{ mac(true) }} LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR8 1 ; INC LR9 1 ;;
{% if s0_k > 2 %}
    ADD LR11 LR2 {{ cr.steps }}.L ;;
    DEC LR11 3 ;;
reduce:
    {{ mac() }} LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR8 1 ; INC LR9 1 ; BLT.S LR9 LR11 reduce ;;
{% endif %}
{% endif %}
    {{ mac(s0_k == 1) }} ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 {% if s0_k > 1 %}; INC LR9 1 {% endif %} ;;
    LD.MULT R0 LR0 {{ cr.dot }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.width }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR7 {{ cr.bias }} ;;
    MULT.VE LR10 CR1 0 LR0 {{ cr.width }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    ADD LR6 LR6 {{ cr.steps }}.H ; INC LR7 1 ; INC LR4 1 ;;
    BLT.S LR7 {{ cr.counts }}.L query ;;
    INC LR5 1 ; ADD LR3 LR3 {{ cr.steps }}.L ; ADD LR2 LR2 {{ cr.steps }}.L ;;
    BEQ LR5 {{ cr.counts }}.H done ;;
    BLT.S LR2 LR10 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
