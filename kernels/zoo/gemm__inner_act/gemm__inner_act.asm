{% macro mac(s, first=false) %}MULT.RC.VE LR0 {{ s }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    DEC LR5 1 ; DEC LR9 1 ; SET LR6 {{ cr.n }} ;;
channel:
    SET LR12 CR0 ; SET LR13 {{ cr.pitch }} ;;
pixel:
    SET LR11 LR9 ; SET LR4 LR12 ;;
    SUB LR4 LR4 {{ cr.pitch }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    {{ mac('CR1', true) }} ; LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    {{ mac('CR1') }} ; LD.MULT R0 LR11 {{ cr.coeff }} ; INC LR11 1 ;;
{% for chunk in range((k + 127) // 128) %}
    LD.MULT R1 LR11 {{ cr.coeff }} ; INC LR11 1 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    INC LR10 127 ; DEC LR2 1 ;;
{% set count = [128, k - chunk * 128] | min %}
{% if count <= 32 %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ;;
{% for j in range(count) %}
    {{ mac('LR2') }} ; INC LR2 1 ;;
    {{ mac('LR10') }} ; INC LR10 1 {% if not loop.last %}; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
{% endfor %}
{% else %}
{% if count > 1 %}    SET LR7 CR0 ;;
    INC LR7 {{ count - 2 }} ;;
reduce_{{ chunk }}:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ;;
    {{ mac('LR2') }} ; INC LR2 1 ;;
    {{ mac('LR10') }} ; INC LR10 1 ; BLT.S LR2 LR7 reduce_{{ chunk }} ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ;;
    {{ mac('LR2') }} ; INC LR2 1 ;;
    {{ mac('LR10') }} ; INC LR10 1 ;;
{% endif %}
{% if not loop.last %}    LD.MULT R0 LR11 {{ cr.coeff }} ; INC LR11 1 ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 pixel ;;
    SET LR9 LR11 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    HALT ;;
