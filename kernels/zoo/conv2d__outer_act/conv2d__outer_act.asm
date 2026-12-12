{% set chunks = (in0_d1 + 127) // 128 %}
{% set p = [1, 128 // out0_d3] | max %}
{% set pack = p if out0_d2 % p == 0 else 1 %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set vertical = out0_d2 <= 64 and out0_d3 % 2 == 0 %}
{% macro digit(acc, extra='') %}
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; {{acc}} ; {{extra}} ;;
{% endmacro %}
{% macro store(ds, target) %}
 ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B {{target}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
channel:
 SET LR3 CR0 ; SET LR5 {{cr.origin}} ;;
 DEC LR3 {{padding}} ;;
output_y:
 SET LR4 CR0 ; SET LR6 LR5 ;;
 DEC LR4 {{padding}} ;;
output_row:
 {% if vertical %}
 SET LR3 CR0 ; SET LR6 LR5 ;;
 DEC LR3 {{padding}} ;;
 {% endif %}
 {% if chunks == 1 and kh * kw <= 32 and padding == 0 and out0_d3 > 128 %}
 SET LR7 {{cr.row_lanes}}.L ;;
 DEC LR7 1 ;;
 {% endif %}
 SET LR14 CR0 ; SET LR1 LR13 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
output_x:
 {% if chunks == 1 and kh * kw <= 32 and padding == 0 and not vertical %}
 SET LR1 LR13 ; SET LR9 LR6 ; LD.MULT R0 LR6 {{cr.in0}} ;;
 INC LR1 2 ; SET LR10 LR6 ; ADD LR9 LR9 {{cr.pitch}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 {% for y in range(kh) %}
 {% for x in range(kw) %}
 {% set last = loop.last and y == kh - 1 %}
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR14 {{full}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 {% if not last %}{% if x == kw - 1 %}; SET LR10 LR9 ; ADD LR9 LR9 {{cr.pitch}}{% else %}; INC LR10 1{% endif %}{% endif %} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR14 {{full}} {% if not last %}; LD.MULT R0 LR10 {{cr.in0}}{% else %}; INC LR4 {{stride}} ; INC LR6 {{stride * chunks}} ; BGE.S LR4 {{cr.row_lanes}}.H finish_inc{% endif %} ;;
 {% if not last %}LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 ;;{% endif %}
 {% endfor %}
 {% endfor %}
 {% elif chunks == 1 and kh * kw <= 32 %}
 SET LR1 LR13 ; SET LR7 LR3 ; SET LR9 LR6 ;;
 INC LR1 2 ;;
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
 SET LR1 LR13 ; SET LR7 LR3 ; SET LR9 LR6 ;;
 INC LR1 2 ;;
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
 {% if vertical %}
 INC LR14 1 ; INC LR3 {{stride}} ; ADD LR6 LR6 {{cr.row_step}} ;;
 BLT.S LR3 {{cr.limits}}.L output_x ;;
 SET LR7 CR0 ;;
 INC LR7 {{2 * out0_d2}} ;;
 BGE.S LR14 LR7 vertical_store ;;
 SET LR3 CR0 ; SET LR6 LR5 ;;
 DEC LR3 {{padding}} ;;
 INC LR4 {{stride}} ; INC LR6 {{stride * chunks}} ; B output_x ;;
 vertical_store:
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 {% for n in range(3) %}
 INC LR2 1 ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.row_lanes}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 {% endfor %}
 INC LR2 1 ;;
 INC LR4 {{stride}} ; INC LR5 {{2 * stride * chunks}} ;;
 BLT.S LR4 {{cr.limits}}.H output_row ;;
 ADD LR13 LR13 {{cr.coeff_step}} ; BLT.S LR2 {{cr.output_rows}} channel ;;
 HALT ;;
 {% elif not (chunks == 1 and kh * kw <= 32 and padding == 0) %}
 INC LR14 1 ; INC LR4 {{stride}} ; INC LR6 {{stride * chunks}} ;;
 BGE.S LR4 {{cr.limits}}.H finish_y ;;
 {% endif %}
 {% if not vertical %}
 {% if out0_d3 > 128 %}
 {% if chunks == 1 and kh * kw <= 32 and padding == 0 %}
 INC LR14 1 ; BLT.S LR14 LR7 output_x ;;
 {% else %}
 BLT.S LR14 {{cr.row_lanes}}.L output_x ;;
 {% endif %}
 {{ store(full, 'next_width_chunk') }}
next_width_chunk:
 INC LR2 1 ; B output_row ;;
 {% else %}
 {% if chunks == 1 and kh * kw <= 32 and padding == 0 %}
 INC LR14 1 ; B output_x ;;
 {% else %}
 B output_x ;;
 {% endif %}
 {% endif %}
 {% if chunks == 1 and kh * kw <= 32 and padding == 0 %}
 finish_inc:
 INC LR14 1 ;;
 {% endif %}
finish_y:
 {% if pack > 1 %}
 BGE.S LR14 {{cr.row_lanes}}.L finish_row ;;
 INC LR3 {{stride}} ; ADD LR5 LR5 {{cr.row_step}} ;;
 SET LR4 CR0 ; SET LR6 LR5 ;;
 DEC LR4 {{padding}} ; B output_x ;;
finish_row:
 {% endif %}
 {{ store(cr.full ~ '.H', 'next_output_y') }}
next_output_y:
 INC LR2 4 ; INC LR3 {{stride}} ; ADD LR5 LR5 {{cr.row_step}} ;;
 BLT.S LR3 {{cr.limits}}.L output_y ;;
 ADD LR13 LR13 {{cr.coeff_step}} ; BLT.S LR2 {{cr.output_rows}} channel ;;
 HALT ;;
 {% endif %}
{% if padding and not (chunks == 1 and kh * kw <= 32) %}
skip_x:
 SET LR12 LR4 ; INC LR1 {{2 * chunks}} {% if chunks > 1 %}; INC LR10 {{chunks - 1}}{% endif %} ; B next_x ;;
skip_y:
 INC LR1 {{2 * chunks * kw}} ; B next_y ;;
{% endif %}
