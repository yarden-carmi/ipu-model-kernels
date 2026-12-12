// Transpose by gathering each output row from spatial input rows.
// kept isa:scratch-roundtrip: comparison results must pass through memory to
// re-enter MULT, and clamping before the transpose preserves small values.
{% macro chunk(n, tag, ds) %}
    SET LR8 LR7 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    DEC LR9 1 {% if n > 1 %}; INC LR10 {{ n - 2 }}{% else %}; DEC LR10 1{% endif %} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
stage_{{ tag }}:
    MULT.EE LR3 {{ cr.scale_up }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR13 {{ cr.neg_hi }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.work }} ;;
    MULT.VE LR14 CR1 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; INC LR8 {{ (in0_d1 + 127) // 128 }} ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR13 {{ cr.lower }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR9 ; INC LR9 1 ; BLT.S LR9 LR10 stage_{{ tag }} ;;
    SET LR7 LR8 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; DEC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.work2 }} ; INC LR8 1 ;;
    DEC LR9 1 {% if n > 2 %}; INC LR10 {{ n - 3 }}{% elif n == 2 %}; DEC LR10 1{% endif %} ;;
{% if n > 1 %}
gather_{{ tag }}:
    MULT.EE LR14 CR1 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one_full }}.H ; INC LR9 1 ; LD.MULT R0 LR8 {{ cr.work2 }} ; INC LR8 1 ; BLT.S LR9 LR10 gather_{{ tag }} ;;
{% endif %}
    MULT.EE LR14 CR1 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one_full }}.H ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.work }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.work }} ;;
    MULT.VE LR14 {{ cr.scale_down }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR12 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ; SET LR10 CR0 ;;
{% for i in range(1, 5) %}
    INC LR10 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR10 ;;
{% endfor %}
    MULT.EE LR14 CR0 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR14 ;;
    LD.MULT R1 LR14 {{ cr.work }} ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 128 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR3 CR0 ;;
channel:
    ADD LR7 LR6 LR5 ; SET LR11 CR0 ;;
height:
{% for block in range((in0_d3 + 127) // 128) %}
    {{ chunk([128, in0_d3 - block * 128] | min, block, cr.width_tail ~ '.L' if loop.last else cr.one_full ~ '.L') }}
{% endfor %}
    INC LR11 1 ;;
    BLT.S LR11 LR15 height ;;
    INC LR4 1 ; INC LR3 1 ;;
    BLT.S LR3 LR13 same_group ;;
    SET LR3 CR0 ; INC LR5 1 ;;
same_group:
    SET LR10 CR0 ;;
{% for _ in range(in0_d1 // 255) %}
    INC LR10 255 ;;
{% endfor %}
{% if in0_d1 % 255 %}
    INC LR10 {{ in0_d1 % 255 }} ;;
{% endif %}
    BLT.S LR4 LR10 channel ;;
    ADD LR6 LR6 {{ cr.batch_step }} ; INC LR12 1 ; SET LR10 CR0 ;;
    INC LR10 {{ in0_d0 }} ;;
    BLT.S LR12 LR10 batch ;;
    HALT ;;
