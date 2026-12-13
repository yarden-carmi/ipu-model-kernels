{% set chunks = (cin + 127) // 128 %}
{% set packed = cin <= 4 %}
{% set phased = cin in [1, 3, 4] and stride % 4 == 0 and kw <= 8 %}
{% set shift = {1: (2, -2), 3: (13, 1), 4: (0, -16)}.get(cin) %}
{% set stream = not packed and padding == 0 and kh * kw <= 32 and kh * kw * chunks <= 150 %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro bias_digit(acc, extra='') %}
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; {{acc}} {{extra}} ;;
{% endmacro %}
{% macro packed_scan(tag, start) %}
 {% if padding %}
 SET LR12 LR4 ;;
 INC LR12 {{kw - 1}} ; BLT.S LR4 CR0 edge_{{tag}} ;;
 BGE.S LR12 {{cr.input_hw}}.H edge_{{tag}} ;;
 {% endif %}
 SET LR10 LR9 ; SET LR12 CR0 ; SET LR15 CR0 ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ;;
 DEC LR12 {{shift[0]}} ; {{ 'DEC' if shift[1] >= 0 else 'INC' }} LR15 {{shift[1]|abs}} ; LD.MULT R0 LR1 {{cr.weights}} ;;
 {% for x in range(kw) %}
 {% set slot = (start + x) % 8 %}
 {{ packed_dot(slot, '; B next_y' if loop.last else ('' if slot == 7 else '; LD.MULT R0 LR1 ' ~ cr.weights)) }}
 {% if slot == 7 and not loop.last %}
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
 LD.MULT R0 LR1 {{cr.weights}} ;;
 {% endif %}
 {% endfor %}
 {% if padding %}
edge_{{tag}}:
 SET LR8 LR4 ; SET LR10 LR9 ;;
 SET LR12 CR0 ; SET LR15 CR0 ;;
 DEC LR12 {{shift[0]}} ; {{ 'DEC' if shift[1] >= 0 else 'INC' }} LR15 {{shift[1]|abs}} ;;
 {% for x in range(kw) %}
 {% set slot = (start + x) % 8 %}
 {% if padding %}
 BLT.S LR8 CR0 skip_{{tag}}_{{x}} ;;
 BGE.S LR8 {{cr.input_hw}}.H skip_{{tag}}_{{x}} ;;
 {% endif %}
 LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
 LD.MULT R0 LR1 {{cr.weights}} ;;
 {{ packed_dot(slot) }}
 INC LR8 1 {% if slot == 7 %}; INC LR10 1{% endif %} ; B end_{{tag}}_{{x}} ;;
 {% if padding %}
skip_{{tag}}_{{x}}:
 INC LR1 2 ; INC LR8 1 {% if slot == 7 %}; INC LR10 1{% endif %} ;;
end_{{tag}}_{{x}}:
 {% endif %}
 {% endfor %}
 B next_y ;;
 {% endif %}
{% endmacro %}
{% macro packed_dot(slot, extra='') %}
 {% set idx = 'LR12' if slot < 4 else 'LR15' %}
 MULT.RC.VV {{idx}} R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.weights}} ;;
 MULT.RC.VV {{idx}} R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}} ; INC LR1 1 {{extra}} ;;
{% endmacro %}
{% macro tap(next='', preloaded=false) %}
 {% for c in range(chunks) %}
 {% if not preloaded or not loop.first %}LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;{% endif %}
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}} ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ; INC LR1 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}} ; INC LR1 1 {% if not loop.last %}; INC LR10 1 ; LD.MULT R0 LR10 {{cr.in0}}{% else %}{{next}}{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% if packed %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
channel:
 SET LR3 CR0 ; SET LR5 {{cr.origin}} ;;
 DEC LR3 {{padding}} ;;
output_y:
 SET LR4 CR0 ; SET LR6 LR5 ;;
 {% if packed %}
 SET LR14 CR0 ;;
 {% if padding > 8 %}DEC LR14 8 ;;{% elif not padding %}INC LR14 8 ;;{% endif %}
 {% endif %}
 DEC LR4 {{padding}} ;;
output_row:
 SET LR11 CR0 ; SET LR1 LR13 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 {{ bias_digit('ACC.ADD.FIRST', '; INC LR1 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0') }}
 {{ bias_digit('ACC.ADD', '; ADD LR14 LR1 CR1' if stream else '') }}
output_x:
 {% if stream %}
 SET LR1 LR14 ; SET LR10 LR6 ; ADD LR9 LR6 {{cr.pitch}} ; LD.MULT R0 LR6 {{cr.in0}} ;;
 {% else %}
 SET LR1 LR13 ; SET LR7 LR3 ; SET LR9 LR6 ;;
 INC LR1 2 ;;
 {% endif %}
 {% if stream %}
 {% for y in range(kh) %}
 {% for x in range(kw) %}
 {% if not loop.last %}
 {{ tap('; INC LR10 1 ; LD.MULT R0 LR10 ' ~ cr.in0) }}
 {% elif y + 1 < kh %}
 {{ tap('; SET LR10 LR9 ; ADD LR9 LR9 ' ~ cr.pitch ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0) }}
 {% else %}
 {{ tap() }}
 {% endif %}
 {% endfor %}
 {% endfor %}
 {% else %}
tap_y:
 {% if padding %}
 BLT.S LR7 CR0 skip_y ;;
 BGE.S LR7 {{cr.input_hw}}.L skip_y ;;
 {% endif %}
 {% if phased %}
 SET LR15 LR4 ;;
 INC.MODP2 LR15 CR0 3 ;;
 SET LR12 CR0 ;;
 INC LR12 {{(-padding) % 8}} ;;
 BNE LR15 LR12 packed_phase_b ;;
 {{ packed_scan('a', (-padding) % 8) }}
packed_phase_b:
 {{ packed_scan('b', (4 - padding) % 8) }}
 {% else %}
 SET LR8 LR4 ; SET LR10 LR9 ;;
tap_x:
 {% if padding %}
 BLT.S LR8 CR0 skip_x ;;
 BGE.S LR8 {{cr.input_hw}}.H skip_x ;;
 {% endif %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 {% if packed %}
 {# Select input lanes from the packed row, and one weight lane at a time. #}
 SET LR15 LR8 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0 ;;
 INC.MODP2 LR15 CR0 3 ;;
 SET LR12 LR15 ;;
 {% for c in range(cin - 1) %}
 ADD LR15 LR15 LR12 ;;
 {% endfor %}
 SET LR12 CR0 ;;
 {% for digit in range(2) %}
 {% for c in range(cin) %}
 MULT.RC.VE LR12 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{cr.lane_limit}}.H {% if not loop.first %}; INC LR12 16 ; INC LR15 1{% endif %} {% if loop.last %}; INC LR1 1 {% if digit == 0 %}; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0{% endif %}{% endif %} ;;
 {% endfor %}
 {% if digit == 0 %}
 SET LR12 CR0 ; DEC LR15 {{cin - 1}} ;;
 {% endif %}
 {% endfor %}
 {% else %}
 {{ tap() }}
 {% endif %}
next_x:
 {% if packed %}
 INC LR8 1 ;;
 SET LR12 LR8 ;;
 INC.MODP2 LR12 CR0 3 ;;
 BNE LR12 CR0 packed_same ;;
 INC LR10 1 ;;
packed_same:
 SET LR12 LR4 ;;
 {% else %}
 SET LR12 LR4 ; INC LR8 1 ; INC LR10 1 ;;
 {% endif %}
 INC LR12 {{kw}} ;;
 BLT.S LR8 LR12 tap_x ;;
 {% endif %}
next_y:
 INC LR7 1 ; SET LR12 LR3 ; ADD LR9 LR9 {{cr.pitch}} ;;
 INC LR12 {{kh}} ;;
 BLT.S LR7 LR12 tap_y ;;
 {% endif %}
 INC LR11 1 ; INC LR4 {{stride}} {% if not packed %}; ADD LR6 LR6 {{cr.lane_limit}}.H{% endif %} ;;
 BGE.S LR4 {{cr.limits}}.H finish_y ;;
 {% if packed %}
 BLT.S LR4 LR14 packed_output_same ;;
 {% for i in range((stride + 7) // 8) %}
 INC LR6 1 ; INC LR14 8 ;;
 {% if not loop.last %}BLT.S LR4 LR14 packed_output_same ;;{% endif %}
 {% endfor %}
packed_output_same:
 {% endif %}
 {% if out0_d3 > 128 %}
 BLT.S LR11 {{cr.lane_limit}}.L output_x ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ; B output_row ;;
 {% else %}
 B output_x ;;
 {% endif %}
finish_y:
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR3 {{stride}} ; ADD LR5 LR5 {{cr.row_step}} ;;
 INC LR2 1 ;;
 BLT.S LR3 {{cr.limits}}.L output_y ;;
 ADD LR13 LR13 {{cr.coeff_step}} ; BLT.S LR2 {{cr.output_rows}} channel ;;
 HALT ;;
{% if padding %}
{% if not phased %}
skip_x:
 INC LR1 {{2 * chunks}} {% if chunks > 1 %}; INC LR10 {{chunks - 1}}{% endif %} ; B next_x ;;
{% endif %}
skip_y:
 {% for x in range(kw) %}
 INC LR1 {{2 * chunks}} ;;
 {% endfor %}
 B next_y ;;
{% endif %}
{% else %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
new_channel:
 SET LR4 CR0 ; SET LR6 {{cr.origin}} ;;
 DEC LR4 {{padding}} ;;
new_x:
 SET LR3 CR0 ; SET LR5 LR6 ;;
 DEC LR3 {{padding}} ;;
new_row:
 SET LR11 CR0 ; SET LR1 LR13 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 {{ bias_digit('ACC.ADD.FIRST', '; INC LR1 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0') }}
 {{ bias_digit('ACC.ADD', '; INC LR1 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0') }}
 {{ bias_digit('ACC.ADD', '; INC LR1 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.weights ~ ' LR0') }}
 {{ bias_digit('ACC.ADD') }}
new_pixel:
 SET LR1 LR13 ; SET LR7 LR3 ; SET LR9 LR5 ;;
 INC LR1 4 ;;
new_tap_y:
 {% if padding %}
 BLT.S LR7 CR0 new_skip_y ;;
 BGE.S LR7 {{cr.input_hw}}.L new_skip_y ;;
 {% endif %}
 SET LR8 LR4 ; SET LR10 LR9 ;;
new_tap_x:
 {% if padding %}
 BLT.S LR8 CR0 new_skip_x ;;
 BGE.S LR8 {{cr.input_hw}}.H new_skip_x {% if chunks == 1 %}; LD.MULT.CYCLIC LR1 {{cr.weights}} LR0{% endif %} ;;
 {% endif %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 {{ tap(preloaded=(padding > 0 and chunks == 1)) }}
new_next_x:
 SET LR12 LR4 ; INC LR8 1 ; INC LR10 1 ;;
 INC LR12 {{kw}} ;;
 BLT.S LR8 LR12 new_tap_x ;;
new_next_y:
 INC LR7 1 ; SET LR12 LR3 ; ADD LR9 LR9 {{cr.pitch}} ;;
 INC LR12 {{kh}} ;;
 BLT.S LR7 LR12 new_tap_y ;;
 INC LR11 1 ; INC LR3 {{stride}} ; ADD LR5 LR5 {{cr.row_step}} ;;
 BGE.S LR3 {{cr.limits}}.L new_finish_x ;;
 {% if out0_d2 > 128 %}
 BLT.S LR11 {{cr.lane_limit}}.L new_pixel ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ; B new_row ;;
 {% else %}
 B new_pixel ;;
 {% endif %}
new_finish_x:
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR4 {{stride}} ; ADD LR6 LR6 {{cr.lane_limit}}.H ;;
 INC LR2 1 ;;
 BLT.S LR4 {{cr.limits}}.H new_x ;;
 ADD LR13 LR13 {{cr.coeff_step}} ; BLT.S LR2 {{cr.output_rows}} new_channel ;;
 HALT ;;
 {% if padding %}
new_skip_x:
 INC LR1 {{4 * chunks}} {% if chunks > 1 %}; INC LR10 {{chunks - 1}}{% endif %} ; B new_next_x ;;
new_skip_y:
 {% for x in range(kw) %}
 INC LR1 {{4 * chunks}} ;;
 {% endfor %}
 B new_next_y ;;
 {% endif %}
{% endif %}
