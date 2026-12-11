{# Read in0's view directly: flat source index is i0 + D0*i1 + D0*D1*i2.
   LR4 holds the source item's first padded row, and LR5 its column. #}
{% set blocks = (in0_d2 + 127) // 128 %}
{% macro add_row(label, count, mask) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR12 {{ count - 1 }} ; INC LR2 1 ; DEC LR11 1 ;;
{{ label }}_element:
{% if in0_d2 <= 128 %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR10 LR5 ;;
{% else %}
{% if in0_d2 <= 256 %}
    SET LR9 LR4 ; SET LR10 LR5 ; BLT.S LR5 LR14 {{ label }}_load ;;
    DEC LR10 128 ; INC LR9 1 ;;
{% else %}
    SET LR9 LR4 ; SET LR10 LR5 ;;
{{ label }}_split:
    BLT.S LR10 LR14 {{ label }}_load ;;
    DEC LR10 128 ; INC LR9 1 ; B {{ label }}_split ;;
{% endif %}
{{ label }}_load:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% endif %}
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.masks }}.L ; ADD LR4 LR4 {{ cr.step_rows }} ; ADD LR5 LR5 {{ cr.step_lane }} ; INC LR11 1 ;;
{% if (out0_d0 * out0_d1) % in0_d2 %}
    BLT.S LR5 {{ cr.in0_d2 }} {{ label }}_next ;;
    SUB LR5 LR5 {{ cr.in0_d2 }} ; INC LR4 {{ blocks }} ;;
{{ label }}_next:
{% endif %}
    BLT.S LR11 LR12 {{ label }}_element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    INC LR14 128 ;;
batch:
    SET LR2 LR15 ; SET LR6 LR7 ; SET LR8 CR0 ;;
item:
    SET LR4 CR0 ; SET LR5 LR6 ; SET LR3 CR0 ;;
base_split:
    BLT.S LR5 {{ cr.in0_d2 }} base_ready ;;
    SUB LR5 LR5 {{ cr.in0_d2 }} ; INC LR4 {{ blocks }} ; B base_split ;;
base_ready:
{% if blocks > 1 %}
    INC LR3 {{ blocks - 1 }} ;;
block:
    {{ add_row('full', 128, 'CR15.L') }}
    DEC LR3 1 ;;
    BNE LR3 CR0 block ;;
{% endif %}
    {{ add_row('tail', (out0_d2 - 1) % 128 + 1, cr.masks ~ '.H') }}
    ADD LR2 LR2 {{ cr.skip }} ; ADD LR6 LR6 {{ cr.out0_d0 }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.out0_d1 }} item ;;
    INC LR15 {{ blocks }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.out0_d0 }} batch ;;
    HALT ;;
