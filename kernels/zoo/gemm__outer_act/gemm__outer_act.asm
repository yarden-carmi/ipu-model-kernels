{% macro mac(s, a='ADD') %}MULT.RC.VE LR0 {{ s }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ a }}{% endmacro %}
{% if k <= 32 %}
{% macro coeff(reg) %}LD.MULT {{ reg }} LR11 {{ cr.coeff }} ; INC LR11 1{% endmacro %}
{% macro bias(slot, mode) %}MULT.RC.VE {{ slot }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ mode }}{% endmacro %}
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
    {{ coeff('R0') }} ;;
    {{ coeff('R1') }} ; SET LR8 {{ cr.tiles }} ;;
strip:
    {{ bias('LR7', 'ADD.FIRST') }} ; SET LR4 LR12 ; SET LR2 CR0 ;;
    {{ bias('LR14', 'ADD') }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR10 LR7 ;;
{% for i in range(k) %}
    {{ mac('LR2') }} {% if i %}; INC LR2 1{% endif %} {% if not loop.last %}; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
{% if not loop.last %}    {{ mac('LR10') }} {% if i %}; INC LR10 1{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% endif %}
{% endfor %}
    DEC LR8 1 ;;
    BEQ LR8 CR0 tail_store ;;
    {{ mac('LR10') }} {% if k > 1 %}; INC LR10 1{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B stored ;;
tail_store:
    {{ mac('LR10') }} {% if k > 1 %}; INC LR10 1{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 {{ cr.tiles }} ;;
stored:
    INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 strip ;;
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
    SET LR11 LR9 ; SET LR4 LR12 ; SET LR14 {{ cr.chunks }} ;;
    DEC LR11 1 ; SUB LR4 LR4 {{ cr.pitch }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    {{ mac('CR1', 'ADD.FIRST') }} ; LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    {{ mac('CR1') }} ; LD.MULT R0 LR11 {{ cr.coeff }} ; INC LR11 1 ;;
chunk:
    LD.MULT R1 LR11 {{ cr.coeff }} ; INC LR11 1 ; SET LR2 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; SET LR7 {{ cr.limit }} ;;
{% if k <= 32 %}
{% for i in range(k) %}
    {{ mac('LR2') }} {% if i %}; INC LR2 1{% endif %} ;;
    {{ mac('LR10') }} {% if i %}; INC LR10 1{% endif %} {% if not loop.last %}; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
{% endfor %}
{% else %}
    DEC LR2 1 ; DEC LR10 1 ;;
reduce:
    {{ mac('LR2') }} ; INC LR2 1 ; INC LR10 1 ;;
    {{ mac('LR10') }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; BLT.S LR2 LR7 reduce ;;
    {{ mac('LR2') }} ; INC LR2 1 ; INC LR10 1 ;;
    {{ mac('LR10') }} ;;
    DEC LR14 1 ; BEQ LR14 CR1 finish ;;
    LD.MULT R0 LR11 {{ cr.coeff }} ; INC LR11 1 ; B chunk ;;
finish:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 strip ;;
    ADD LR9 LR11 CR1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR3 LR3 {{ cr.batch_pitch }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
{% endif %}
