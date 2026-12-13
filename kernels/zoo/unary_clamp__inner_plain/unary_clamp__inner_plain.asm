{# Clamp in the input layout before gathering, preserving small values. #}
{% macro clamp_row() %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.clamped }} LR2 ; INC LR2 1 ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR4 LR8 clamp_row ;;
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ; INC LR10 128 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ; SET LR1 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    ADD LR8 LR14 {{ cr.width_step }} ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
clamp_plane:
    SET LR4 CR0 ;;
clamp_row:
    {{ clamp_row() }}
    INC LR3 1 ; BLT.S LR3 LR13 clamp_plane ;;
    SET LR12 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
plane:
{% for block in range((in0_d3 + 127) // 128) %}
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ [128, in0_d3 - block * 128] | min - 1 }} ;;
pixel_{{block}}:
{% for group in range((in0_d2 + 127) // 128) %}
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR7 LR9 ;;
    SET LR1 LR12 ;;
{% if group %}
    SET LR8 CR1 ;;
offset_{{block}}_{{group}}:
    ADD LR1 LR1 {{ cr.width_step }} ; INC LR8 1 ; BLT.S LR8 LR10 offset_{{block}}_{{group}} ;;
{% if group > 1 %}
{% for i in range(group - 1) %}
    SET LR8 CR1 ;;
offset_{{block}}_{{group}}_{{i}}:
    ADD LR1 LR1 {{ cr.width_step }} ; INC LR8 1 ; BLT.S LR8 LR10 offset_{{block}}_{{group}}_{{i}} ;;
{% endfor %}
{% endif %}
{% endif %}
{% if [128, in0_d2 - group * 128] | min > 1 %}
    SET LR8 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.clamped }} LR0 ;;
    INC LR8 {{ [128, in0_d2 - group * 128] | min - 2 }} ;;
gather_{{block}}_{{group}}:
    MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 LR9 ; ADD LR1 LR1 {{ cr.width_step }} ; LD.MULT.CYCLIC LR1 {{ cr.clamped }} LR0 ; DEC LR8 1 ; BLT.S CR0 LR8 gather_{{block}}_{{group}} ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.clamped }} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 LR9 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one_full }}.{% if group == (in0_d2 + 127) // 128 - 1 %}H{% else %}L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
    SUB LR5 LR5 LR9 ; INC LR11 1 ; BLT.S LR11 LR15 pixel_{{block}} ;;
    INC LR12 1 ;;
{% endfor %}
    ADD LR12 LR12 LR14 ; INC LR3 1 ; BLT.S LR3 LR13 plane ;;
    HALT ;;
