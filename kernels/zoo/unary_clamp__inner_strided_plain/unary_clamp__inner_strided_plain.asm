// Gather one spatial position into channel lanes, then clamp that row.
{% macro compute(ds, branch) %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST {% if out0_d1 == 1 %}; SET LR7 LR9{% endif %} ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SUB LR5 LR5 LR9 ; INC LR11 1 ; BLT.S LR11 LR15 {{ branch }} ;;
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 {% if out0_d1 == 1 and in0_d3 <= 32 %}; SET LR7 LR9{% endif %} ;;
    LD.MULT R1 LR0 {{ cr.work }} ; DEC LR3 1 {% if out0_d1 > 1 %}; SET LR13 CR1{% endif %} ;;
{% if out0_d1 == 1 and in0_d3 <= 32 %}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
single_row:
{% for pixel in range(in0_d3) %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 LR9 ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work2 }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; SET LR7 LR9 ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR0 {{ cr.work }} {% if loop.last %}; SET LR5 CR0{% endif %} ;;
    MULT.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if not loop.last %}; SUB LR5 LR5 LR9{% else %}; INC LR12 1 ; INC LR14 1 ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; BLT.S LR14 LR1 single_row{% endif %} ;;
{% endfor %}
    HALT ;;
{% else %}
{% if out0_d1 > 1 %}
    INC LR13 1 ;;
{% endif %}
{% for group in range((out0_d1 + 127) // 128) %}
    SET LR12 CR0 ; SET LR14 CR0 ;;
{% for _ in range(group) %}
    SET LR6 {{ cr.row_step }} ;;
{% for _ in range(7) %}
    ADD LR6 LR6 LR6 ;;
{% endfor %}
    ADD LR12 LR12 LR6 ;;
{% endfor %}
row_{{ group }}:
{% for block in range((in0_d3 + 127) // 128) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ; SET LR6 CR0 {% if out0_d1 == 1 %}; SET LR7 LR9{% endif %} ;;
    INC LR15 {{ [128, in0_d3 - block * 128] | min - 1 }} {% if out0_d1 == 1 %}; SET LR2 LR12 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
pixel_{{ group }}_{{ block }}:
{% if out0_d1 != 1 %}
    SET LR2 LR12 ; SET LR7 LR9 {% if [128, out0_d1 - group * 128] | min == 128 %}; SET LR8 LR10{% endif %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if [128, out0_d1 - group * 128] | min > 1 %}
{% if [128, out0_d1 - group * 128] | min != 128 %}
    SET LR8 CR0 ;;
    INC LR8 {{ [128, out0_d1 - group * 128] | min }} ;;
{% endif %}
channel_{{ group }}_{{ block }}:
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 LR9 ; ADD LR2 LR2 {{ cr.row_step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR8 1 ; BNE LR8 LR13 channel_{{ group }}_{{ block }} ;;
{% else %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 LR9 ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
{% endif %}
{% if [128, out0_d1 - group * 128] | min > 1 %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 LR9 ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
{% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.work2 }} LR10 ;;
    {{ compute(cr.tail ~ '.L' if group == (out0_d1 + 127) // 128 - 1 else cr.active_full ~ '.L', 'pixel_' ~ group ~ '_' ~ block) }}
{% if (in0_d3 + 127) // 128 > 1 %}
    INC LR12 1 ;;
{% endif %}
{% endfor %}
    INC LR14 1 {% if (in0_d3 + 127) // 128 == 1 %}; INC LR12 1{% endif %} ; BLT.S LR14 LR1 row_{{ group }} ;;
{% endfor %}
    HALT ;;
{% endif %}
