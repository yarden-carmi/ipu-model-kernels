{% macro affine(next_load, branch, first=false, next_const=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; INC LR11 1 ; {% if not next_load %}INC LR6 1 ; {% endif %}{% if first %}LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; {% endif %};;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 1 ; {% if first %}LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; {% endif %};;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if next_load %}LD.MULT R0 LR11 {{ cr.in0 }} ; {% endif %}{% if next_const %}LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; {% endif %}{{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ; DEC LR10 1 ; INC LR13 8 ;;
    BNE LR13 {{ cr.blocks }} channel ; LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
packed_channel:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {% for i in range(7) %}
    {{ affine(true, '', i == 0) }}
    {% endfor %}
    {{ affine(false, 'BLT.S LR6 ' ~ cr.pixels ~ ' packed_channel', next_const=true) }}
    HALT ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ; SET LR14 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; DEC LR14 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; BEQ LR14 CR0 tail ;;
row:
    {{ affine(true, 'BLT.S LR12 LR14 row') }}
tail:
    {{ affine(false, 'BLT.S LR6 ' ~ cr.pixels ~ ' channel') }}
    HALT ;;
