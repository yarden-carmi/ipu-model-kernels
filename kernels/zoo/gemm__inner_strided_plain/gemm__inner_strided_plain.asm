{% macro load_weight(slot) %}LD.MULT.CYCLIC LR4 {{cr.w}} {{slot}} ; INC LR4 1{% endmacro %}
{% macro dot(scalar, first=false) %}
{% for p in range(2) %}
    MULT.RC.VE {{'LR1' if p == 1 else 'LR0'}} {{scalar}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; {{load_weight('LR1' if p == 0 else 'LR0')}}{% if not first and p == 0 %} ; INC LR3 1 ; DEC LR7 1{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ;;
    SET LR8 CR0 ; SET LR9 {{cr.minusone}} ; SET LR10 {{cr.rows}} ;;
row:
    SET LR4 {{cr.minusone}} ; SET LR6 {{cr.tiles}} ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR3 LR9 ; SET LR7 {{cr.s0_k}} ;;
    {{dot('CR1', true)}}
load_input:
    LD.MULT R0 LR2 {{cr.in0}} ;;
lane:
    {{dot('LR3')}}
    BEQ LR7 CR0 finish ;;
    BNE LR3 {{cr.last_lane}} lane ;;
    INC LR2 1 ; SET LR3 {{cr.minusone}} ; B load_input ;;
finish:
    LD.MULT.CYCLIC LR5 {{cr.in1}} LR1 ; DEC LR6 1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; SET LR8 LR2 ; SET LR9 LR3 ;;
    DEC LR10 1 ;;
    BNE LR9 {{cr.last_lane}} row_check ;;
    INC LR8 1 ; SET LR9 {{cr.minusone}} ;;
row_check:
    BNE LR10 CR0 row ;;
    HALT ;;
