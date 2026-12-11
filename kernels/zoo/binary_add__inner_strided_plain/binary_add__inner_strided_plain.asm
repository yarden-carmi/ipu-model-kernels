{# Gather the other view at i0 + D0*i1 + D0*D1*i2. LR1/LR2
   track the padded source item's first row and the column within it. #}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; SET LR15 LR3 ; INC LR3 1 ; SET LR4 CR0 ;;
{% endmacro %}
{% set last_elements = ((out0_d1 - 1) % 1024 + 1) * out0_d2 %}
{% set skip_rows = (1024 * out0_d2 + 127) // 128 - (last_elements + 127) // 128 %}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
batch:
    SET LR6 LR9 ; SET LR8 CR0 ;;
group:
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    ADD LR11 LR11 LR11 ;;
    ADD LR11 LR11 LR11 ;;
    ADD LR11 LR11 LR11 ;;
item:
    SET LR1 CR0 ; SET LR2 LR6 ; SET LR7 CR0 ;;
base_split:
    BLT.S LR2 {{ cr.width }} input_row ;;
    SUB LR2 LR2 {{ cr.width }} ; ADD LR1 LR1 LR13 ; B base_split ;;
input_row:
    SET LR10 CR0 ; LD.MULT R1 LR12 {{ cr.in1 }} ;;
    DEC LR10 128 ; INC LR12 1 ;;
element:
    SET LR5 LR1 ; SET LR15 LR2 ;;
{% if in0_d2 > 128 %}
lane_split:
    BLT.S LR15 LR14 lane_ready ;;
    DEC LR15 128 ; INC LR5 1 {% if in0_d2 > 256 %}; B lane_split{% endif %} ;;
{% endif %}
lane_ready:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR0 CR0 ;;
    MULT.EE LR15 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.step_rows }} ; ADD LR2 LR2 {{ cr.step_lane }} ;;
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; INC LR7 1 ;;
    INC LR4 1 ; INC LR10 1 ;;
    BLT.S LR4 LR14 not_full ;;
    {{ store('CR15.L') }}
not_full:
    BGE.S LR7 {{ cr.width }} item_end ;;
{% if (in0_d0 * in0_d1) % in0_d2 %}
    BLT.S LR2 {{ cr.width }} no_carry ;;
    SUB LR2 LR2 {{ cr.width }} ; ADD LR1 LR1 LR13 ;;
no_carry:
{% endif %}
    BNE LR10 CR0 element ;;
    B input_row ;;
item_end:
    INC LR8 1 ; ADD LR6 LR6 {{ cr.batches }} ; DEC LR11 1 ;;
    BGE.S LR8 {{ cr.items }} batch_end ;;
    BNE LR11 CR0 item ;;
{% if (1024 * out0_d2) % 128 %}
    {{ store(cr.tail ~ '.H') }}
{% endif %}
    B group ;;
batch_end:
{% if last_elements % 128 %}
    {{ store(cr.tail ~ '.L') }}
{% endif %}
    SET LR10 CR0 ;;
{% for bit in range(17, -1, -1) %}
    ADD LR10 LR10 LR10 ;;
{% if (skip_rows // (2 ** bit)) % 2 %}    INC LR10 1 ;;
{% endif %}
{% endfor %}
{% if skip_rows %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR10 1 ;;
pad_rows:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; DEC LR10 1 ; BNE LR10 CR0 pad_rows ;;
{% endif %}
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.batches }} batch ;;
    HALT ;;
