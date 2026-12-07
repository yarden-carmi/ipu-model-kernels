{% macro mac(s, a='ADD') %}MULT.RC.VE LR0 {{ s }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ a }}{% endmacro %}
{% if k <= 32 and in0_d3 > 1 %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR15 {{ cr.batches }} ;;
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR14 CR0 ;;
    DEC LR5 1 ; INC LR7 128 ; INC LR14 128 ;;
    INC LR14 128 ;;
batch:
    SET LR6 {{ cr.n }} ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
channel:
    LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR7 ; INC LR11 1 ; SET LR12 LR3 ;;
    LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR14 ; INC LR11 1 ; SET LR13 {{ cr.pitch }} ;;
    LD.MULT R0 LR11 {{ cr.coeff }} ; INC LR11 1 ;;
    LD.MULT R1 LR11 {{ cr.coeff }} ; INC LR11 1 ;;
strip:
    MULT.RC.VE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR12 ; SET LR2 CR0 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR10 LR7 ;;
{% for i in range(k) %}
    {{ mac('LR2') }} {% if i %}; INC LR2 1{% endif %} {% if not loop.last %}; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
    {{ mac('LR10') }} {% if i %}; INC LR10 1{% endif %} {% if not loop.last %}; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 strip ;;
    DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR3 LR3 {{ cr.batch_pitch }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR15 {{ cr.batches }} ;;
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR9 CR0 ; SET LR6 {{ cr.n }} ;;
channel:
    SET LR12 LR3 ; SET LR13 {{ cr.pitch }} ;;
strip:
    SET LR11 LR9 ; SET LR4 LR12 ;;
    DEC LR11 1 ; SUB LR4 LR4 {{ cr.pitch }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    {{ mac('CR1', 'ADD.FIRST') }} ; LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    {{ mac('CR1') }} ;;
{% for c in range((k + 127) // 128) %}
    LD.MULT R0 LR11 {{ cr.coeff }} ; INC LR11 1 ;;
    LD.MULT R1 LR11 {{ cr.coeff }} ; INC LR11 1 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ;;
{% set count = [128, k - c * 128] | min %}
{% if count <= 32 %}
{% for i in range(count) %}
    {{ mac('LR2') }} {% if i %}; INC LR2 1{% endif %} ;;
    {{ mac('LR10') }} {% if i %}; INC LR10 1{% endif %} {% if not loop.last %}; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
{% endfor %}
{% else %}
    DEC LR2 1 ; DEC LR10 1 ; SET LR7 CR0 ;;
    INC LR7 {{ count - 2 }} ;;
reduce_{{ c }}:
    {{ mac('LR2') }} ; INC LR2 1 ; INC LR10 1 ;;
    {{ mac('LR10') }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; BLT.S LR2 LR7 reduce_{{ c }} ;;
    {{ mac('LR2') }} ; INC LR2 1 ; INC LR10 1 ;;
    {{ mac('LR10') }} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 strip ;;
    ADD LR9 LR11 CR1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR3 LR3 {{ cr.batch_pitch }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
{% endif %}
