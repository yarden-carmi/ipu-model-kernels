{# Walk the strided view in its storage order. The packed layout changes
   that scalar stream into a mixed-radix row/lane walk. #}
{% set tail = (out0_d0 * out0_d1) % 128 %}
{% macro begin_row() %}
    SET LR4 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% endmacro %}
{% macro finish_row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    INC LR10 127 ;;
{% if tail %}
plane:
    SET LR14 {{ cr.full_rows }} ;;
{% endif %}
row:
    SET LR15 LR10 {% if tail %}; BNE LR14 CR0 load_row ;;
    SET LR15 CR0 {% if tail > 1 %};;
    INC LR15 {{ tail - 1 }}{% endif %} ;;
load_row:
{% else %};;
{% endif %}
    {{ begin_row() }}
gather:
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; BEQ LR5 {{ cr.source_depth }} wrap_depth ;;
    ADD LR3 LR3 {{ cr.source_stride }} ; INC LR5 1 ; B advance ;;
wrap_depth:
    SET LR5 CR0 ; BEQ LR6 {{ cr.source_width }} wrap_width ;;
    INC LR6 1 {% if in0_d0 % 128 %}; INC LR2 {{ in0_d0 % 128 }}{% endif %} {% if in0_d0 // 128 %}; INC LR9 {{ in0_d0 // 128 }}{% endif %} ;;
    BLE.S LR2 LR10 base_row ;;
    DEC LR2 128 ; INC LR9 1 ; B base_row ;;
wrap_width:
    SET LR6 CR0 ; INC LR7 1 ;;
    BLE.S LR7 LR10 reset_width ;;
    SET LR7 CR0 ; INC LR8 1 ;;
reset_width:
    SET LR2 LR7 ; SET LR9 LR8 ;;
base_row:
    SET LR3 LR9 ;;
advance:
    BEQ LR4 LR15 add_row ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR4 1 ; B gather ;;
add_row:
    LD.MULT R0 LR1 {{ cr.in1 }} {% if tail %}; BEQ LR14 CR0 store_tail{% endif %} ;;
    {{ finish_row('CR15.L') }}
{% if tail %}
    INC LR1 1 ; DEC LR14 1 ; B row ;;
store_tail:
    {{ finish_row(cr.tail ~ '.L') }}
    INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} plane ;;
{% else %}
    INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} row ;;
{% endif %}
    HALT ;;
