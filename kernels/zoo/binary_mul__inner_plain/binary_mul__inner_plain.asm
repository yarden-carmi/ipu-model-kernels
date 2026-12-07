{% macro row(half, prefetch, control='') %}
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR1 1 {% if prefetch %}; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% endif %} {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.full_limit }} ;;
    SUB LR1 LR0 CR1 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BEQ {{ cr.groups }} CR1 final_dispatch ;;
    BEQ {{ cr.chunks }} CR1 single_loop ;;
full_loop:
    {{ row('H', true, '; BLT.S LR1 LR3 full_loop') }}
    {{ row('L', true, '; ADD LR3 LR3 ' ~ cr.chunks ~ ' ; BLT.S LR1 ' ~ cr.group_tail_limit ~ ' full_loop') }}
final_full:
    {{ row('H', true, '; BLT.S LR1 LR3 final_full') }}
final_tail:
    {{ row('L', false, '; HALT') }}
single_loop:
    {{ row('L', true, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.group_limit ~ ' single_loop') }}
    BEQ CR0 CR0 final_tail ;;
final_dispatch:
    BEQ {{ cr.chunks }} CR1 final_tail ;;
    BEQ CR0 CR0 final_full ;;
