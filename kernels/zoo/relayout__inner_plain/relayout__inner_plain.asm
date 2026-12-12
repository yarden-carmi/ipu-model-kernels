{% if in0_d2 % 8 == 0 and numel % 128 == 0 and (in0_d1 * in0_d2) % 128 == 0 %}
{% macro zeros(label) %}
{% if in0_d1 % 256 %}
    SET LR12 CR0 ;;
{{ label }}:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.skip_limit }} {{ label }} ;;
{% endif %}
{% endmacro %}
    SET LR0 LR14 ; SET LR1 LR15 ; SET LR2 LR14 ;;
    SET LR3 LR15 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR7 7 ; INC LR8 7 ; INC LR9 7 ;;
    INC LR10 7 ; DEC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
vec:
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    BLT.S LR10 {{ cr.total }} vec_more ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    {{ zeros('vpad_final') }}
    HALT ;;
vec_more:
    INC LR10 8 ;;
    BLT.S LR8 {{ cr.limit }} v_no_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; SET LR8 CR0 ;;
    SET LR2 LR14 ; SET LR3 LR15 ; INC LR8 7 ; B v_stored ;;
v_no_store:
    ADDBI LRD2 8 ; INC LR8 8 ;;
v_stored:
    BLT.S LR9 {{ cr.width }} v_same_item ;;
    SET LR9 CR0 ; SET LR7 CR0 ; SET LR0 LR14 ;;
    INC LR9 7 ; INC LR7 7 ; SET LR1 LR15 ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    BLT.S LR11 {{ cr.items }} v_next_item ;;
    SET LR11 CR0 ;;
    {{ zeros('vpad_plane') }}
    B vec ;;
v_next_item:
    INC LR11 1 ; B vec ;;
v_same_item:
    INC LR9 8 ;;
    BLT.S LR7 {{ cr.limit }} v_same_input ;;
    SET LR7 CR0 ; SET LR0 LR14 ; SET LR1 LR15 ;;
    INC LR7 7 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; B vec ;;
v_same_input:
    ADDBI LRD0 8 ; INC LR7 8 ; B vec ;;
{% else %}
{% macro padding(label) %}
{% if (256 - in0_d1 % 256) % 256 %}
    SET LR8 CR0 ;;
{{ label }}:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.skip_limit }} {{ label }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
element:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ;;
    BLT.S LR5 {{ cr.total }} not_last ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {{ padding('pad_final') }}
    HALT ;;
not_last:
    INC LR5 1 ;;
    BLT.S LR4 {{ cr.limit }} no_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR4 CR0 ; B stored ;;
no_store:
    INC LR4 1 ;;
stored:
    BLT.S LR6 {{ cr.width }} same_item ;;
    SET LR6 CR0 ; SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BLT.S LR7 {{ cr.items }} next_item ;;
    SET LR7 CR0 ;;
    {{ padding('pad_plane') }}
    B element ;;
next_item:
    INC LR7 1 ; B element ;;
same_item:
    INC LR6 1 ;;
    BLT.S LR3 {{ cr.limit }} same_input ;;
    SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; B element ;;
same_input:
    INC LR3 1 ; B element ;;
{% endif %}
