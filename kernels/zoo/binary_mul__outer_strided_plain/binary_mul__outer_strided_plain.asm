{# Each channel occupies the same consecutive pixel rows in both layouts. #}
{% macro affine(next_row, control='', update='', preload=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; {{ update }} {% if preload %}LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;{% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; {% if preload %}LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;{% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if next_row %}LD.MULT R0 LR11 {{ cr.in0 }} ; {% endif %}{{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR6 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    DEC LR10 1 ; SET LR11 CR0 ; SET LR8 CR0 ;;
    INC LR8 4 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR9 {{ cr.blocks }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; BNE LR9 LR8 generic ;;
    {{ affine(true, preload=true) }}
    {% for i in range(2) %}
    {{ affine(true) }}
    {% endfor %}
tail:
    {{ affine(false, 'INC LR6 1', 'INC LR7 1 ;') }}
    BLT.S LR6 {{ cr.channels }} channel ;;
    SET LR6 CR0 ; BLT.S LR7 {{ cr.groups }} channel ;;
    HALT ;;
generic:
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 tail ;;
row:
    {{ affine(true, 'BLT.S CR0 LR9 row', 'DEC LR9 1 ;') }}
    BEQ CR0 CR0 tail ;;
