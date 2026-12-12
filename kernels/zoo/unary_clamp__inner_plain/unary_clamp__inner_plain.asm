// Gather the channel dimension from the input's spatial rows.
{% macro group(n, tag, ds) %}
{% if in0_d1 == 1 %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR3 {{ cr.scale_up }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR13 {{ cr.neg_hi }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.work }} ;;
    MULT.VE LR14 CR1 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR13 {{ cr.lower }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.work }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.work }} ;;
    MULT.VE LR14 {{ cr.scale_down }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    SET LR8 LR7 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    DEC LR9 1 {% if n > 1 %}; INC LR10 {{ n - 2 }}{% else %}; DEC LR10 1{% endif %} ;;
stage_{{tag}}:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 {{ cr.scale_up }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR13 {{ cr.neg_hi }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.work }} ;;
    MULT.VE LR14 CR1 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR13 {{ cr.lower }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR9 ; INC LR9 1 ; ADD LR8 LR8 {{ cr.plane_step }} ; BLT.S LR9 LR10 stage_{{tag}} ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR7 LR8 ;;
    SET LR8 CR0 ;;
    DEC LR9 1 {% if n > 2 %}; INC LR10 {{ n - 3 }}{% elif n == 2 %}; DEC LR10 1{% endif %} ;;
    LD.MULT R0 LR8 {{ cr.work2 }} ;;
{% if n > 1 %}
gather_{{tag}}:
    MULT.EE LR14 CR1 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one_full }}.H ; INC LR9 1 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.work2 }} ; BLT.S LR9 LR10 gather_{{tag}} ;;
{% endif %}
    MULT.EE LR14 CR1 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one_full }}.H ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.work }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.work }} ;;
    MULT.VE LR14 {{ cr.scale_down }} 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR14 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 128 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ; SET LR10 CR0 ;;
{% for i in range(1, 5) %}
    INC LR10 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR10 ;;
{% endfor %}
    MULT.EE LR14 CR0 0 LR14 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR14 ;;
    LD.MULT R1 LR14 {{ cr.work }} ;;
{% for b in range(in0_d0) %}
    SET LR11 CR0 ; SET LR5 LR6 ;;
height_{{b}}:
{% for block in range((in0_d3 + 127) // 128) %}
    SET LR3 CR0 ; SET LR12 CR0 ;;
pixel_{{b}}_{{block}}:
    SET LR7 LR5 ;;
{% for g in range((in0_d1 + 127) // 128) %}
    {{ group([128, in0_d1 - g * 128] | min, b ~ '_' ~ block ~ '_' ~ g, cr.tail ~ '.L' if loop.last else cr.one_full ~ '.L') }}
{% endfor %}
    INC LR3 1 ; INC LR12 1 ; SET LR10 CR0 ;;
    INC LR10 {{ [128, in0_d3 - block * 128] | min }} ;;
    BLT.S LR12 LR10 pixel_{{b}}_{{block}} ;;
    INC LR5 1 ;;
{% endfor %}
    INC LR11 1 ; BLT.S LR11 LR15 height_{{b}} ;;
    SET LR6 LR5 ;;
{% endfor %}
    HALT ;;
