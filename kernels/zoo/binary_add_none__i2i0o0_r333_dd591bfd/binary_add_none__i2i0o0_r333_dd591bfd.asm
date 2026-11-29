{% macro gather(s) %}
{% if in0_d1 % 32 == 16 and s > 0 %}
    BLT.S LR15 LR7 low_{{ s }} ;;
    ADDBI LRD0 {{ -64 if s % 2 else 64 }}{% if s % 2 %} ; INC LR14 1{% endif %} ; B adjusted_{{ s }} ;;
low_{{ s }}:
    ADDBI LRD0 {{ 64 if s % 2 else -64 }} ;;
adjusted_{{ s }}:
{% endif %}
    LD.MULT R0 LR14 {{ cr.in0 }}{% if s > 0 %} ; ADDBI LRD2 4{% endif %} ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR14 {{ ((s+1)*in0_d1)//32 - (s*in0_d1)//32 }} ;;
{% if in0_d1 % 32 == 16 and s % 2 %}
    BLT.S LR15 LR7 restored_{{ s }} ;;
    DEC LR14 1 ;;
restored_{{ s }}:
{% endif %}
{% endmacro %}
    SET LR1 {{ cr.indices }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ; SET LR6 CR0 ; SET LR11 CR0 ;;
    INC LR6 32 ; SET LR11 {{ cr.out0_d1 }} ; SET LR12 CR0 ;;
    SET LR7 CR0 ;;
    INC LR7 16 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
row:
    SET LR14 LR12 ; SET LR10 CR0 ;;
    INC LR10 {{ out0_d2 // 8 }} ;;
chunk:
    SET LR3 {{ cr.indices }} ;;
{% for s in range(8) %}{{ gather(s) }}{% endfor %}
{% if in0_d1 % 32 == 16 %}
    BLT.S LR15 LR7 last_low ;;
    ADDBI LRD0 64 ; B last_done ;;
last_low:
    ADDBI LRD0 -64 ;;
last_done:
{% endif %}
    LD.MULT R1 LR13 {{ cr.in1 }} ;;
    MULT.VE LR5 CR1 0 LR4 {{ cr.active }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; DEC LR10 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; BNE LR10 CR0 chunk ;;
    ADDBI LRD0 4 ; INC LR15 1 ; DEC LR11 1 ;;
    BNE LR15 LR6 next_row ;;
    SET LR1 {{ cr.indices }} ; SET LR15 CR0 ; INC LR12 1 ;;
next_row:
    BNE LR11 CR0 row ;;
    HALT ;;
