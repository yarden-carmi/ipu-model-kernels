{# Shared scalar address adjustment. #}
{% macro step(r,n) %}
{% for slab in range(0,n|abs,261120) %}
{% for tile in range(slab,[slab+261120,n|abs]|min,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endfor %}
{% endmacro %}
{% if spatial and cout == 64 and chunks * in0_d3 <= 256 %}
{# Produce a packed output row in channel order, two heights at a time. #}
{% macro packed_pixel(slot) %}
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
 {% if slot %} INC LR11 64 ;; {% endif %}
 packed_channel_{{ slot }}:
 LD.MULT R0 LR5 {{ cr.weights }} ; SET LR10 LR5 ;;
 INC LR10 1 ;;
 MULT.EE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.tail }}.L ; LD.MULT R0 LR10 {{ cr.weights }} ;;
 INC LR10 1 ;;
 MULT.EE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.tail }}.L ;;
 {% for y in range(3) %}
 SET LR7 LR2 ;;
 {% if y %}INC LR7 {{y}} ;;{% endif %}
 BLT.S LR7 CR0 packed_skip_y_{{slot}}_{{y}} ;;
 BGE.S LR7 {{ cr.input_hw }}.L packed_skip_y_{{slot}}_{{y}} ;;
 {% for x in range(3) %}
 SET LR8 LR1 ;;
 {% if x %}INC LR8 {{x}} ;;{% endif %}
 BLT.S LR8 CR0 packed_skip_{{slot}}_{{y}}_{{x}} ;;
 BGE.S LR8 {{ cr.input_hw }}.H packed_skip_{{slot}}_{{y}}_{{x}} ;;
 SET LR9 LR13 ; SET LR15 CR0 ;;
 {{ step('LR9', ((y-padding)*in0_d3 + x-padding)*chunks) }}
 {% if chunks > 2 %}packed_chunk_{{slot}}_{{y}}_{{x}}:{% endif %}
 {% for c in range(chunks if chunks <= 2 else 1) %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
 LD.MULT R0 LR10 {{ cr.weights }} ;;
 INC LR10 1 ;;
 MULT.RC.VV LR12 R0 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; LD.MULT R0 LR10 {{ cr.weights }} ;;
 INC LR10 1 ;;
 MULT.RC.VV LR12 R0 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR9 1 ; INC LR15 1 ;;
 {% endfor %}
 {% if chunks > 2 %}BLT.S LR15 LR14 packed_chunk_{{slot}}_{{y}}_{{x}} ;;{% endif %}
 B packed_next_{{slot}}_{{y}}_{{x}} ;;
 packed_skip_{{slot}}_{{y}}_{{x}}:
 INC LR10 {{2*chunks}} ;;
 packed_next_{{slot}}_{{y}}_{{x}}:
 {% endfor %}
 B packed_next_y_{{slot}}_{{y}} ;;
 packed_skip_y_{{slot}}_{{y}}:
 INC LR10 {{6*chunks}} ;;
 packed_next_y_{{slot}}_{{y}}:
 {% endfor %}
 INC LR5 {{2+18*chunks}} ; INC LR11 1 ; INC LR4 1 ;;
 BLT.S LR4 {{cr.blocks}}.L packed_channel_{{slot}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
 SET LR6 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
 INC LR14 {{chunks}} ;;
 {{step('LR1',-padding)}}
 packed_x:
 SET LR2 CR0 ; SET LR13 LR6 ;;
 {{step('LR2',-padding)}}
 packed_y:
 {{packed_pixel(0)}}
 INC LR2 {{stride}} ;;
 BGE.S LR2 {{cr.yend}} packed_odd ;;
 {{step('LR13',stride*in0_d3*chunks)}}
 {{packed_pixel(1)}}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 INC LR3 1 ;;
 INC LR2 {{stride}} ;;
 {{step('LR13',stride*in0_d3*chunks)}}
 BLT.S LR2 {{cr.yend}} packed_y ;;
 B packed_next_x ;;
 packed_odd:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 INC LR3 1 ;;
 packed_next_x:
 INC LR1 {{stride}} ;;
 {{step('LR6',stride*chunks)}}
 BLT.S LR1 {{cr.xend}} packed_x ;;
 HALT ;;
{% elif spatial and chunks == 1 and stride == 1 and out0_d3 <= 128 %}
{# Keep weight digits resident while sweeping the valid columns of a tap.
   The two left corners use one digit on the short-channel path. #}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro sweep(y, x) %}
 {% set single = cin <= 64 and y != 1 and x == 0 %}
 {% set lo = [0, padding - x] | max %}
 {% set hi = [out0_d3, in0_d3 + padding - x] | min %}
 {% if hi > lo %}
 SET LR9 LR11 ; SET LR6 CR0 ; LD.MULT R0 LR10 {{ cr.weights }} ; INC LR10 1 ;;
 SET LR8 CR0 {% if not single %}; LD.MULT R1 LR10 {{ cr.weights }}{% endif %} ; INC LR10 1 ;;
 {{ step('LR9', lo + x - 1) }}
 {{ step('LR6', lo - 1) }}
 {% if hi - lo > 1 %}{{ step('LR8', hi - (1 if single else 2)) }}{% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ; INC LR9 1 ;;
 {% if hi - lo > 1 %}
 sweep_{{ y }}_{{ x }}:
 MULT.RC.VV LR12 R0 0 LR12 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ full }} ; INC LR6 1 {% if single %}; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ; INC LR9 1 ; BLT.S LR6 LR8 sweep_{{ y }}_{{ x }}{% endif %} ;;
 {% if not single %}
 MULT.RC.VV LR12 R1 0 LR12 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ full }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ; INC LR9 1 ; BLT.S LR6 LR8 sweep_{{ y }}_{{ x }} ;;
 {% endif %}
 {% endif %}
 MULT.RC.VV LR12 R0 0 LR12 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ full }} ; INC LR6 1 ;;
 {% if not single %}
 MULT.RC.VV LR12 R1 0 LR12 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ full }} ;;
 {% endif %}
 {% else %}
 INC LR10 2 ;;
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 SET LR12 CR0 ;;
 sweep_channel:
 SET LR1 CR0 ; SET LR14 CR0 ; SET LR3 LR0 ;;
 {{ step('LR1', -padding) }}
 {{ step('LR14', -padding * (in0_d3 + 1)) }}
 sweep_row:
 SET LR10 LR4 ; SET LR11 LR14 ; SET LR7 LR1 ; LD.MULT R0 LR4 {{ cr.weights }} ;;
 MULT.VE LR12 CR1 0 LR12 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
 MULT.VE LR12 CR1 0 LR12 {{ full }} {{ qi }} ; ACC.ADD ;;
 {% for y in range(3) %}
 {% if padding %}
 BLT.S LR7 CR0 sweep_skip_{{ y }} ;;
 BGE.S LR7 {{ cr.input_hw }}.L sweep_skip_{{ y }} ;;
 {% endif %}
 {% for x in range(3) %}{{ sweep(y, x) }}{% endfor %}
 {% if padding %}
 B sweep_next_{{ y }} ;;
 sweep_skip_{{ y }}:
 INC LR10 6 ;;
 sweep_next_{{ y }}:
 {% endif %}
 {% if y < 2 %}INC LR7 1 ; ADD LR11 LR11 {{ cr.row_delta }} ;;{% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR14 LR14 {{ cr.row_delta }} ;;
 ADD LR3 LR3 {{ cr.blocks }} ; INC LR1 1 ;;
 BLT.S LR1 {{ cr.yend }} sweep_row ;;
 INC LR4 20 ; INC LR0 1 ;;
 BLT.S LR0 {{ cr.blocks }} sweep_channel ;;
 HALT ;;
{% elif spatial %}
{# Sum input-channel vectors directly into the corresponding spatial lane. #}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR13 128 ;;
spatial_channel:
 SET LR1 CR0 ; SET LR14 CR0 {% if out0_d3 <= 128 %}; SET LR3 LR0{% endif %} ;;
 {{ step('LR1', -padding) }}
 {{ step('LR14', -padding * in0_d3 * chunks) }}
spatial_y:
 SET LR5 CR0 ; SET LR15 LR14 ;;
 {{ step('LR5', -padding) }}
 {{ step('LR15', -padding * chunks) }}
spatial_chunk:
 SET LR6 CR0 ; SET LR10 LR4 ; LD.MULT R0 LR4 {{ cr.weights }} ;;
 MULT.VE LR12 CR1 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ;;
 LD.MULT R0 LR10 {{ cr.weights }} ;;
 MULT.VE LR12 CR1 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
spatial_pixel:
 {% if chunks == 1 %}
 BLT.S LR1 CR0 spatial_edges ; SET LR7 LR1 ; SET LR8 LR5 ;;
 BLT.S LR5 CR0 spatial_edges ;;
 INC LR7 2 ; INC LR8 2 ;;
 BGE.S LR7 {{ cr.input_hw }}.L spatial_edges ;;
 BGE.S LR8 {{ cr.input_hw }}.H spatial_edges ;;
 SET LR10 LR4 ; SET LR11 LR15 ;;
 INC LR10 1 ;;
 {% for y in range(3) %}
 SET LR9 LR11 ;;
 {% for x in range(3) %}
 {% if x == 0 %}LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;{% endif %}
  LD.MULT R0 LR10 {{ cr.weights }} ; INC LR10 1 ; INC LR9 1 ;;
  {# Use just the leading weight digit on alternating taps for the
     96-channel interior; retain both digits at the padded edges. #}
  {% if cin == 96 and (y * 3 + x) % 2 == 0 %}
  MULT.RC.VV LR12 R0 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR10 1 {% if x < 2 %}; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12{% endif %} ;;
  {% else %}
  MULT.RC.VV LR12 R0 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT R0 LR10 {{ cr.weights }} ; INC LR10 1 ;;
  MULT.RC.VV LR12 R0 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L {% if x < 2 %}; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12{% endif %} ;;
  {% endif %}
 {% endfor %}
 {% if y < 2 %}ADD LR11 LR11 {{ cr.row_delta }} ;;{% endif %}
 {% endfor %}
 B spatial_pixel_done ;;
 spatial_edges:
 {% endif %}
 SET LR10 LR4 ; SET LR7 LR1 ; SET LR11 LR15 ;;
 INC LR10 1 ;;
 {% for y in range(3) %}
 BLT.S LR7 CR0 spatial_skip_y_{{ y }} ;;
 BGE.S LR7 {{ cr.input_hw }}.L spatial_skip_y_{{ y }} ;;
 SET LR8 LR5 ; SET LR9 LR11 ;;
 {% for x in range(3) %}
 BLT.S LR8 CR0 spatial_skip_{{ y }}_{{ x }} ;;
 BGE.S LR8 {{ cr.input_hw }}.H spatial_skip_{{ y }}_{{ x }} ;;
 {% for c in range(chunks) %}
 {% if c == 0 %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
 {% endif %}
 LD.MULT R0 LR10 {{ cr.weights }} ; INC LR10 1 ;;
 MULT.RC.VV LR12 R0 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT R0 LR10 {{ cr.weights }} ; INC LR10 1 ; INC LR9 1 ;;
 MULT.RC.VV LR12 R0 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L {% if c + 1 < chunks %}; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12{% endif %} ;;
 {% endfor %}
 B spatial_after_{{ y }}_{{ x }} ;;
spatial_skip_{{ y }}_{{ x }}:
 INC LR10 {{ 2 * chunks }} ; INC LR9 {{ chunks }} ;;
spatial_after_{{ y }}_{{ x }}:
 INC LR8 1 ;;
 {% endfor %}
 B spatial_after_y_{{ y }} ;;
spatial_skip_y_{{ y }}:
 INC LR10 {{ 6 * chunks }} ;;
spatial_after_y_{{ y }}:
 INC LR7 1 ; ADD LR11 LR11 {{ cr.row_delta }} ;;
 {% endfor %}
 {% if chunks == 1 %}spatial_pixel_done:{% endif %}
 INC LR5 {{ stride }} ; INC LR6 1 ; INC LR15 {{ chunks * stride }} ;;
 BGE.S LR5 {{ cr.xend }} spatial_last ;;
 BLT.S LR6 LR13 spatial_pixel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
 INC LR3 1 ; B spatial_chunk ;;
spatial_last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
 {% if out0_d3 <= 128 %}ADD LR3 LR3 {{ cr.blocks }}{% else %}INC LR3 1{% endif %} ;;
 {% for s in range(stride) %}ADD LR14 LR14 {{ cr.row_delta }} {% if loop.last %}; INC LR1 {{ stride }}{% endif %} ;;{% endfor %}
 BLT.S LR1 {{ cr.yend }} spatial_y ;;
 INC LR4 {{ 2 + 18 * chunks }} ; INC LR0 1 ;;
 BLT.S LR0 {{ cr.blocks }} spatial_channel ;;
 HALT ;;
{% elif cin <= 3 and cout <= 128 and kh == 3 and kw == 3 and stride == 1 and padding == 0 %}
{% macro small_tap() %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR9 1 ;;
 {% for c in range(cin) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR11 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% if loop.last %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 {{ 1 + 2 * (16 - cin) }} ;;
 {% else %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% endif %}
 {% endfor %}
{% endmacro %}
small_y:
 SET LR2 CR0 ;;
small_x:
 SET LR4 CR0 ; SET LR14 LR1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
 {% for y in range(3) %}
 SET LR9 LR14 ;;
 {% for x in range(3) %}{{ small_tap() }}{% endfor %}
 {% if y < 2 %}ADD LR14 LR14 {{ cr.input_hw }}.H ;;{% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR1 1 ; INC LR2 1 ;;
 INC LR13 1 ; BLT.S LR2 {{ cr.xend }} small_x ;;
 ADD LR1 LR1 {{ cr.row_delta }} ; INC LR0 1 ;;
 BLT.S LR0 {{ cr.yend }} small_y ;;
 HALT ;;
{% else %}
{# On these 3x3 paths, use the leading digit alone for every fourth channel.
   Keep the interleaved weight layout so the fallback still has both digits. #}
{% set sparse_residual = (cin == 96 and padding == 1 or cin == 48 and padding == 0) and cout == 64 and kh == 3 and kw == 3 and stride == 1 %}
{% if fork %}
{# Each cyclic window joins the upper copy of one pixel to the lower
   copy of another, keeping their independent NX8 scales. The reduced
   precision tap pair is only used with E1 inputs. #}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set unroll = 16 if cout % 16 == 0 else (8 if cout % 8 == 0 else 1) %}
{% macro dots(tag,split,next_y) %}
dots_{{ tag }}:
    {% for i in range(unroll) %}
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 {% if not split and i + 1 == unroll %}; SET LR6 LR{{3+next_y}} ; BLT.S LR7 LR13 dots_{{ tag }}{% endif %} ;;
    {% if split %}
    MULT.RC.VV LR11 R0 0 LR15 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; LD.MULT R0 LR1 {{ cr.weights }} ; INC LR1 1 {% if i + 1 == unroll %}; SET LR6 LR{{3+next_y}} ; BLT.S LR7 LR0 dots_{{ tag }}{% endif %} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
{% macro pair(tag,ax,by,bx,split,next_y,scaled=false) %}
    INC LR6 {{ax}} ; SET LR8 LR{{3+by}} ; SET LR7 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.row_delta }} LR15 ;;
    INC LR8 {{bx}} ; DEC LR7 1 ; LD.MULT.CYCLIC LR8 {{ cr.yend if scaled else cr.row_delta }} LR10 ;;
    {{ dots(tag,split,next_y) }}
{% endmacro %}
    INC LR10 128 ; INC LR11 64 ; INC LR14 2 ; BNE {{ cr.qf_in0 }}.L {{ cr.full }}.H outer_setup ;;
    SET LR0 {{ cr.kernel_last }} ;;
    ADD LR0 LR0 {{ cr.kernel_last }} ;;
    MULT.VE LR15 CR0 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; DEC LR8 1 ;;
zero_halo:
    INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR8 ; BLT.S LR8 LR0 zero_halo ;;
    SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR12 {{ cr.input_hw }}.H ;;
    INC LR12 2 ;;
pack_y:
    SET LR2 CR0 ;;
pack_x:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR2 1 ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR14 ; INC LR12 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.row_delta }} LR12 ;;
    MULT.VE LR15 {{ cr.blocks }} 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.yend }} LR12 ; BLT.S LR2 {{ cr.input_hw }}.H pack_x ;;
    INC LR6 1 ; INC LR12 2 ;;
    BLT.S LR6 {{ cr.input_hw }}.L pack_y ;;
    SET LR2 CR0 ;;
    SET LR14 {{ cr.input_hw }}.H ;;
    INC LR14 2 ;;
    SET LR3 CR0 ; SET LR4 LR14 ;;
    ADD LR5 LR14 LR14 ;;
    {% if cout >= 2 %} INC LR13 {{ cout - 2 }} ;; {% else %} DEC LR13 1 ;; {% endif %}
    SET LR0 LR13 ;;
    INC LR0 1 ;;
packed_y:
    SET LR2 CR0 ;;
packed_x:
    SET LR1 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR1 1 ; SET LR6 LR3 ; LD.MULT R0 LR1 {{ cr.weights }} ;;
    {{ pair(1,1,2,1,true,1) }}
    {{ pair(2,0,1,2,true,0) }}
    {{ pair(3,2,2,0,false,0) }}
    {{ pair(4,0,2,2,false,1) }}
    {{ pair(5,1,1,1,false,0,true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
    INC LR9 1 ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.xend }} packed_x ;;
    INC LR3 2 ; INC LR4 2 ; INC LR5 2 ;;
    SET LR8 LR3 ;;
    {{ step('LR8', 2 * (in0_d3 + 2)) }}
    BLT.S LR8 {{ cr.kernel_last }} packed_y ;;
    HALT ;;
{% endif %}

{# Stream both weight digits while keeping the input chunk in R0.
   The lookahead after the last residual can read the zero sentinel. #}
{% macro channel(high) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 {% if high %}; INC LR11 1{% else %}; BLT.S LR11 LR10 channels{% endif %} ;;
{% endmacro %}

{% macro store(mask) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
{% endmacro %}

{# Reduce the input chunks directly into one output lane. The next
   coefficient row is loaded alongside the current dot product. #}
{% macro dot_tap() %}
 {% set unroll = 8 if cout % 8 == 0 else 1 %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ; DEC LR4 1 ; SET LR7 {{ cr.full }}.H ;;
 {% if chunks == 2 %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR10 ; INC LR9 1 ;;
 {% endif %}
 LD.MULT R0 LR4 {{ cr.weights }} ; INC LR4 1 ;;
 dot_channels:
 {% for c in range(unroll) %}
 {% for digit in range(dot_digits) %}
 MULT.RC.VV {{ 'LR11' if digit < 2 else 'LR10' }} R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L {% if digit == 0 %}; INC LR7 1{% endif %} ; LD.MULT R0 LR4 {{ cr.weights }} ; INC LR4 1 {% if loop.last and c == unroll - 1 %}; BLT.S LR7 LR12 dot_channels{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR9 1 ;;
{% endmacro %}

{% if fork %}
outer_setup:
 INC LR12 2 ;;
{% endif %}
 {% if dot %}
 INC LR10 128 ; INC LR12 {{ cout - 1 }} ;;
 {% endif %}
 {{ step('LR0', -padding) }}
 {{ step('LR1', -padding * (in0_d3 + 1) * chunks) }}
 oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -padding) }}
 ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
 {% if fork %}{{ step('LR4', 2 + 7 * cout) }}{% endif %}
 block:
 {% if fork %}INC LR4 1 ;{% endif %} LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
 ky:
 SET LR6 CR0 ; SET LR9 LR14 {% if padding %}; ADD LR7 LR0 LR5{% endif %} ;;
 {% if padding %}
 BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip_row ;;
 {% endif %}
 kx:
 {% if padding %}
 ADD LR8 LR2 LR6 {% if chunks > 1 %}; SET LR7 CR0{% endif %} ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip ;;
 {% endif %}
 {% if dot %}
 {{ dot_tap() }}
 {% else %}
 {% if chunks > 1 %}
 {% if not padding %}SET LR7 CR0 ;;{% endif %}
 INC LR7 {{ chunks }} ;;
 {% endif %}
 {% if chunks > 1 %}
 chunk:
 {% endif %}
{% if fork %}
 SET LR10 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
 INC LR10 63 ; DEC LR11 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
{% elif chunks > 1 %}
 {% if in0_d1 % 128 != 0 %}
 SET LR10 {{ cr.panel_tail }}.H ; BEQ LR7 CR1 chunk_load ;;
 SET LR10 CR0 ;;
 INC LR10 128 ;;
 chunk_load:
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ; SET LR10 {{ cr.panel_tail }}.H ;;
 {% endif %}
 DEC LR10 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ; SET LR10 {{ cr.panel_tail }}.H ;;
 DEC LR10 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% endif %}
  {% if sparse_residual %}DEC LR10 1 ;;{% endif %}
 channels:
   {% if sparse_residual %}
  {% for i in range(4) %}
  {% if i < 3 %}
  {{ channel(true) }}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  {% else %}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 2 ; INC LR11 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 {% if loop.last %}; BLT.S LR11 LR10 channels{% endif %} ;;
  {% endif %}
  {% endfor %}
  {% else %}
  {% if chunks == 1 and cin <= 3 %}
  {% for i in range(cin) %}
  {{ channel(true) }}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  {% endfor %}
  {% else %}
  {% if chunks == 1 and cin % 4 == 0 %}
  {% for i in range(3) %}
  {{ channel(true) }}
  MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  {% endfor %}
  {% endif %}
  {{ channel(true) }}
  {{ channel(false) }}
  {% endif %}
  {% endif %}
{% if chunks > 1 %}
 DEC LR7 1 ; INC LR9 1 ; BNE LR7 CR1 chunk ;;
 {% endif %}
 {% endif %}
 {% if not dot and not fork and cin % 16 %}
 {{ step('LR4', 2 * (16 - cin % 16)) }}
 {% endif %}
 {% if padding and kw > 1 %}next:{% endif %}
 {% if fork %}
 INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR12 kx ;;
 {% else %}
  {% if kw > 1 %}INC LR6 1 {% if chunks == 1 and not dot %}; INC LR9 1{% endif %} ; BLT.S LR6 {{ cr.kernel_last }}.L kx ;;{% endif %}
 {% endif %}
 {% if padding %}next_row:{% endif %}
 {% if fork %}
 INC LR5 1 ; ADD LR14 LR14 {{ cr.input_hw }}.H ; BLT.S LR5 LR12 ky ;;
 {% else %}
 {% if kh > 1 %}
 {% if chunks == 1 %}
 INC LR5 1 ; ADD LR14 LR14 {{ cr.input_hw }}.H ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 {% else %}
 {{ step('LR14', in0_d3 * chunks) }}
 INC LR5 1 ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 {% endif %}
 {% endif %}
 {% endif %}
 {% if not fork %}
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 {% endif %}
 {{ store(cr.tail ~ '.L') }}
 INC LR13 1 ; B advance ;;
 {% if not fork %}
 fullstore:
 {{ store(cr.full ~ '.L') }}
 INC LR13 1 ; B block ;;
 {% endif %}
 advance:
 {% if cout >= 128 and cout % 128 == 0 %}
 {{ step('LR13', (out0_d2 - 1) * (cout // 128)) }}
 {% endif %}
 {% if stride * chunks > 255 %}{{ step('LR1', stride * chunks - 255) }}{% endif %}
 INC LR1 {{ [stride * chunks, 255] | min }} ; INC LR2 {{ stride }} ;;
 {% if fork %}
  BLT.S LR2 {{ cr.xend }} ox ;;
  INC LR0 1 ;;
 ADD LR8 LR0 CR1 ;;
 BLT.S LR8 {{ cr.input_hw }}.L oy ;;
 {% else %}
  BLT.S LR2 {{ cr.xend }} ox ;;
 {% if cout >= 128 and cout % 128 == 0 %}
 {{ step('LR13', -(out0_d3 * out0_d2 - 1) * (cout // 128)) }}
 {% endif %}
 ADD LR1 LR1 {{ cr.row_delta }} ; INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 {% endif %}
 HALT ;;
 {% if padding %}
 skip:
 {% if fork %}INC LR4 128 ; B next ;;{% else %}ADD LR4 LR4 {{ cr.panel_tail }}.L {% if chunks > 1 %}; INC LR9 {{ chunks }}{% endif %} ; B {{ 'next' if kw > 1 else 'next_row' }} ;;{% endif %}
 skip_row:
 {% if fork %}{{ step('LR4', 384) }}{% else %}{% for x in range(kw) %} ADD LR4 LR4 {{ cr.panel_tail }}.L ;; {% endfor %}{% endif %}
 B next_row ;;
 {% endif %}
{% endif %}
