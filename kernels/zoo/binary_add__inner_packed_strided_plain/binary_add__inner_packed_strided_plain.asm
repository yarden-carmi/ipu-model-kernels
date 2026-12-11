{# The other view addresses the stored input by i0 + D0*i1 + D0*D1*i2. #}
{% set aligned = (in0_d1 * in0_d2) % 128 == 0 %}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; SET LR15 LR3 ; INC LR3 1 ; SET LR4 LR11 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    SET LR13 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR11 127 ; INC LR14 255 ;;
batch:
    SET LR4 LR11 ; SET LR5 CR0 ; SET LR6 LR9 ;;
{% if aligned %}
base_split:
    BLT.S LR6 LR13 base_ready ;;
    DEC LR6 128 ; INC LR5 1 ; B base_split ;;
base_ready:
{% endif %}
    SET LR8 CR0 ;;
item:
    SET LR1 LR5 ; SET LR2 LR6 ; SET LR7 CR0 ;;
element:
    BNE LR4 LR11 in1_ready ;;
    LD.MULT R1 LR3 {{ cr.in1 }} ;;
in1_ready:
{% if aligned %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.step_rows }} ; INC LR4 1 ;;
{% if (in0_d0 * in0_d1) % 128 %}
    ADD LR2 LR2 {{ cr.step_lane }} ;;
    BLT.S LR2 LR13 input_ready ;;
    DEC LR2 128 ; INC LR1 1 ;;
input_ready:
{% endif %}
{% else %}
    SET LR1 CR0 ; SET LR15 LR2 ;;
plane_split:
    BLT.S LR15 {{ cr.step_lane }} row_split ;;
    SUB LR15 LR15 {{ cr.step_lane }} ; ADD LR1 LR1 LR12 ; B plane_split ;;
row_split:
    BLT.S LR15 LR13 address_ready ;;
    DEC LR15 128 ; INC LR1 1 ; B row_split ;;
address_ready:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR15 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.step_rows }} ; INC LR4 1 ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; INC LR7 1 ; BLT.S LR4 LR14 not_full ;;
    {{ store('CR15.L') }}
not_full:
    BLT.S LR7 {{ cr.width }} element ;;
    INC LR8 1 ;;
    BGE.S LR8 {{ cr.items }} batch_end ;;
    ADD LR6 LR6 {{ cr.batches }} ;;
{% if aligned %}
item_split:
    BLT.S LR6 LR13 item ;;
    DEC LR6 128 ; INC LR5 1 ; B item_split ;;
{% else %}
    B item ;;
{% endif %}
batch_end:
{% if (out0_d1 * out0_d2) % 128 %}
    {{ store(cr.tail ~ '.L') }}
{% endif %}
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.batches }} batch ;;
    HALT ;;
