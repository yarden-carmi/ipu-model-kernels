{% macro chunk(tag, count, first) %}
    LD.MULT R0 LR10 {{ cr.in1 }} ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ; DEC LR2 1 ;;
    {% if count > 1 %}
    MULT.RC.VE LR11 LR2 0 LR11 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ; ADD LR9 LR9 {{ cr.astep }} ; INC LR2 1 ;;
    {% if count > 2 %}
    SET LR15 CR0 ;; INC LR15 {{ count-3 }} ;;
{{ tag }}:
    MULT.RC.VE LR11 LR2 0 LR11 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ; ADD LR9 LR9 {{ cr.astep }} ; INC LR2 1 ; BLT.S LR2 LR15 {{ tag }} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR11 LR2 0 LR11 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first and count == 1 else '' }} ; ADD LR9 LR9 {{ cr.astep }} ; INC LR10 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 LR11 ; SET LR3 CR0 ;;
    SET LR11 CR0 ; SET LR4 {{ cr.groups }} ;;
group:
    SET LR5 {{ cr.heads }} ;;
head:
    SET LR6 {{ cr.n }} ;;
column:
    SET LR7 {{ cr.chunks }} ; SET LR8 LR0 ;;
tile:
    SET LR9 LR8 ; SET LR10 LR1 ;;
    {% if k > 128 %}
    {{ chunk('initial',128,true) }}
    {% if k//128 > 1 %}
    SET LR12 {{ cr.kfull }} ;;
middle:
    {{ chunk('full',128,false) }}
    DEC LR12 1 ; BNE LR12 CR1 middle ;;
    {% endif %}
    {% if k%128 %}{{ chunk('partial',k%128,false) }}{% endif %}
    {% else %}
    {{ chunk('initial',k,true) }}
    {% endif %}
    BEQ LR7 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR3 1 ; INC LR8 1 ; DEC LR7 1 ; BNE LR7 CR1 tile ;;
    ADD LR1 LR1 {{ cr.bstep }} ; DEC LR6 1 ; BNE LR6 CR1 column ;;
    ADD LR0 LR0 {{ cr.chunks }} ; DEC LR5 1 ; BNE LR5 CR1 head ;;
    SUB LR0 LR0 {{ cr.astep }} ;; ADD LR0 LR0 LR13 ;;
    ADD LR1 LR1 LR14 ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
