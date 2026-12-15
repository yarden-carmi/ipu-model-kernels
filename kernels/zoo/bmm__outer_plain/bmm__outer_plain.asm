{# A is lane-major in M; B holds K lanes. Stream K scalars from B. #}
{% macro chunk(tag, count, first) %}
    LD.MULT R0 LR15 {{ cr.in1 }} ; SET LR7 CR0 ; SET LR8 LR3 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ; DEC LR7 1 ;;
    {% if count > 1 %}
    MULT.RC.VE LR11 LR7 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ; ADD LR8 LR8 {{ cr.krows }} ; INC LR7 1 ;;
    {% if count > 2 %}
    SET LR13 CR0 ;; INC LR13 {{ count-3 }} ;;
{{ tag }}:
    MULT.RC.VE LR11 LR7 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ; ADD LR8 LR8 {{ cr.krows }} ; INC LR7 1 ; BLT.S LR7 LR13 {{ tag }} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR11 LR7 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first and count == 1 else '' }} ; ADD LR3 LR8 {{ cr.krows }} ; INC LR15 1 ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR1 ;;
column:
    SET LR6 CR0 ;;
tile:
    ADD LR3 LR0 LR6 ; SET LR15 LR5 ;;
    {% if k > 128 %}
    {{ chunk('initial',128,true) }}
    {% if k//128 > 1 %}
    SET LR14 CR0 ;; INC LR14 {{ k//128-1 }} ;;
middle:
    {{ chunk('full',128,false) }}
    DEC LR14 1 ; BNE LR14 CR1 middle ;;
    {% endif %}
    {% if k%128 %}{{ chunk('partial',k%128,false) }}{% endif %}
    {% else %}
    {{ chunk('initial',k,true) }}
    {% endif %}
    {% if m % 128 and m > 128 %}
    BEQ LR6 {{ cr.limits }}.L last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
last:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% if m % 128 and m > 128 %}stored:{% endif %}
    INC LR2 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.limits }}.L tile ;;
    ADD LR5 LR5 {{ cr.bstep }} ; INC LR4 1 ; BLT.S LR4 {{ cr.limits }}.H column ;;
    ADD LR0 LR0 {{ cr.batcharows }} ; ADD LR1 LR1 {{ cr.batchbrows }} ; INC LR9 1 ; BLT.S LR9 {{ cr.totalbatch }} batch ;;
    HALT ;;
