{% set chunks = (in0_d1 + 127) // 128 %}
{% set pack = [1, 512 // out0_d3] | max %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro digit(acc, extra='') %}
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; {{acc}} ; {{extra}} ;;
{% endmacro %}
{% macro store(ds, target) %}
 ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B {{target}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
channel:
 SET LR3 CR0 ; SET LR5 {{cr.origin}} ; SET LR15 CR0 ;;
 INC LR15 {{pack}} ;;
 DEC LR3 {{padding}} ;;
output_y:
 SET LR4 CR0 ; SET LR6 LR5 ;;
 DEC LR4 {{padding}} ;;
output_row:
 SET LR14 CR0 ; SET LR1 LR13 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
output_x:
 SET LR1 LR13 ; SET LR7 LR3 ; SET LR9 LR6 ;;
 INC LR1 2 ;;
 {% if chunks == 1 and kh * kw <= 32 and padding == 0 %}
 SET LR10 LR6 ; LD.MULT R0 LR6 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; ADD LR9 LR9 {{cr.pitch}} ;;
 {% for y in range(kh) %}
 {% for x in range(kw) %}
 {% set last = loop.last and y == kh - 1 %}
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR14 {{full}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 {% if not last %}{% if x == kw - 1 %}; SET LR10 LR9 ; ADD LR9 LR9 {{cr.pitch}}{% else %}; INC LR10 1{% endif %}{% endif %} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR14 {{full}} {% if not last %}; LD.MULT R0 LR10 {{cr.in0}}{% endif %} ;;
 {% if not last %}LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 ;;{% endif %}
 {% endfor %}
 {% endfor %}
 {% elif padding == 0 and kh * kw <= 32 and chunks <= 4 %}
 {% for y in range(kh) %}
 SET LR10 LR9 ;;
 {% for x in range(kw) %}
 {% for c in range(chunks) %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {{ digit('AGG.SUM LR14 ' ~ full, 'INC LR1 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0') }}
 {{ digit('AGG.SUM LR14 ' ~ full, 'INC LR1 1 ; INC LR10 1') }}
 {% endfor %}
 {% endfor %}
 {% if not loop.last %}ADD LR9 LR9 {{cr.pitch}} ;;{% endif %}
 {% endfor %}
 {% elif chunks == 1 and kh * kw <= 32 %}
 {% for y in range(kh) %}
 {% if padding %}
 BLT.S LR7 CR0 skip_y_{{y}} ;;
 BGE.S LR7 {{cr.input_hw}}.L skip_y_{{y}} ;;
 {% endif %}
 SET LR8 LR4 ; SET LR10 LR9 ;;
 {% for x in range(kw) %}
 {% if padding %}
 BLT.S LR8 CR0 skip_{{y}}_{{x}} ;;
 BGE.S LR8 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;
 {% endif %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {{ digit('AGG.SUM LR14 ' ~ full, 'INC LR1 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0') }}
 {{ digit('AGG.SUM LR14 ' ~ full, 'INC LR1 1 ; INC LR8 1 ; INC LR10 1' ~ (' ; B end_' ~ y ~ '_' ~ x if padding else '')) }}
 {% if padding %}
skip_{{y}}_{{x}}:
 INC LR1 2 ; INC LR8 1 ; INC LR10 1 ;;
end_{{y}}_{{x}}:
 {% endif %}
 {% endfor %}
 {% if padding %}
 B end_y_{{y}} ;;
skip_y_{{y}}:
 INC LR1 {{2 * kw}} ;;
end_y_{{y}}:
 {% endif %}
 {% if not loop.last %}INC LR7 1 ; ADD LR9 LR9 {{cr.pitch}} ;;{% endif %}
 {% endfor %}
 {% else %}
tap_y:
 {% if padding %}
 BLT.S LR7 CR0 skip_y ;;
 BGE.S LR7 {{cr.input_hw}}.L skip_y ;;
 {% endif %}
 SET LR8 LR4 ; SET LR10 LR9 ;;
tap_x:
 {% if padding %}
 BLT.S LR8 CR0 skip_x ;;
 BGE.S LR8 {{cr.input_hw}}.H skip_x ;;
 {% endif %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 {% for c in range(chunks) %}
 LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {{ digit('AGG.SUM LR14 ' ~ full, 'LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0 ; INC LR1 1') }}
 {{ digit('AGG.SUM LR14 ' ~ full, 'INC LR1 1 ; ' ~ (('INC LR10 1 ; LD.MULT R0 LR10 ' ~ cr.in0) if not loop.last else 'SET LR12 LR4')) }}
 {% endfor %}
next_x:
 INC LR8 1 ; INC LR12 {{kw}} ; INC LR10 1 ;;
 BGE.S LR8 LR12 next_y ;;
 B tap_x ;;
next_y:
 INC LR7 1 ; SET LR12 LR3 ; ADD LR9 LR9 {{cr.pitch}} ;;
 INC LR12 {{kh}} ;;
 BLT.S LR7 LR12 tap_y ;;
 {% endif %}
 INC LR14 1 ; INC LR4 {{stride}} ; INC LR6 {{stride * chunks}} ;;
 BGE.S LR4 {{cr.limits}}.H finish_y ;;
 SET LR12 CR0 ;;
 INC LR12 128 ;;
 BLT.S LR14 LR12 output_x ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ; B output_row ;;
finish_y:
 INC LR3 {{stride}} ; ADD LR5 LR5 {{cr.row_step}} ; DEC LR15 1 ;;
 SET LR12 CR0 ;;
 INC LR12 128 ;;
 BLT.S LR14 LR12 not_full_y ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ; SET LR14 CR0 ;;
not_full_y:
 BGE.S LR3 {{cr.limits}}.L finish_channel ;;
 BEQ LR15 CR0 finish_group ;;
 BEQ LR14 CR0 output_y ;;
 SET LR4 CR0 ; SET LR6 LR5 ;;
 DEC LR4 {{padding}} ; B output_x ;;
finish_group:
 BEQ LR14 CR0 group_stored ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ;;
group_stored:
 SET LR15 CR0 ;;
 INC LR15 {{pack}} ; B output_y ;;
finish_channel:
 BEQ LR14 CR0 channel_stored ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.row_lanes}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ;;
channel_stored:
 {% set rem = (out0_d2 - 1) % pack + 1 %}
 {% set skip = (pack * out0_d3 + 127) // 128 - (rem * out0_d3 + 127) // 128 %}
 {% if skip %}
 MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
 NOP ;;
 {% for _ in range(skip) %}
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.row_lanes}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ;;
 {% endfor %}
 {% endif %}
 ADD LR13 LR13 {{cr.coeff_step}} ; BLT.S LR2 {{cr.output_rows}} channel ;;
 HALT ;;
{% if padding and not (chunks == 1 and kh * kw <= 32) %}
skip_x:
 SET LR12 LR4 ; INC LR1 {{2 * chunks}} {% if chunks > 1 %}; INC LR10 {{chunks - 1}}{% endif %} ; B next_x ;;
skip_y:
 INC LR1 {{2 * chunks * kw}} ; B next_y ;;
{% endif %}
