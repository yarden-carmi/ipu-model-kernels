{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro dot(bias=false, first=false) %}
{% if bias %}MULT.EE LR0 CR1 0 LR0 {{cr.full}}.H {{qi}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR11 {{cr.full}}.H{% else %}MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}}{% endif %}
{% endmacro %}
{% macro chunk(next=false) %}
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} {% if next %}; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; INC LR10 1{% endif %} ;;
{% endmacro %}
{% macro tap_chunks() %}
 SUB LR10 LR14 CR1 ;;
 LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; INC LR10 1 ;;
 {% for c in range(chunks) %}
 {{chunk(not loop.last)}}
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ;;
 SET LR1 CR0 ; SET LR6 {{cr.origin}} ; SET LR11 CR0 ;;
 {% if padding %}DEC LR1 {{padding}} ;;{% endif %}
x_loop:
 SET LR2 CR0 ; SET LR7 LR6 ; SET LR4 CR0 ;;
 {% if padding %}DEC LR2 {{padding}} ;;{% endif %}
y_loop:
 SET LR5 CR0 ; SET LR12 CR0 ;;
 DEC LR5 1 ;;
channel_loop:
 SET LR8 CR0 ; SET LR13 LR7 ;;
 {% if bias %}
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true,true)}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true)}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true)}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true)}} ;;
 {% else %}
 MULT.EE LR0 CR0 0 LR0 {{cr.full}}.H {{qi}} ; AGG.SUM.FIRST LR11 {{cr.full}}.H ; INC LR5 4 ;;
 {% endif %}
{% if chunks == 1 and kh == 3 and kw == 3 %}
 BLT.S LR2 CR0 edge_pixel ;;
 BLT.S LR1 CR0 edge_pixel ;;
 SET LR10 LR2 ;;
 INC LR10 2 ;;
 BGE.S LR10 {{cr.input_hw}}.L edge_pixel ; SET LR10 LR1 ;;
 INC LR10 2 ;;
 BGE.S LR10 {{cr.input_hw}}.H edge_pixel ;;
 {% for y in range(3) %}
 SET LR14 LR13 ;;
 LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
 {% for x in range(3) %}
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ; INC LR14 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} {% if x < 2 %}; LD.MULT.CYCLIC LR14 {{cr.in0}} LR0{% endif %} ;;
 {% endfor %}
 ADD LR13 LR13 {{cr.row_delta}} {% if y == 2 %}; INC LR11 1{% endif %} ;;
 {% endfor %}
 B pixel_done ;;
 edge_pixel:
{% for y in range(3) %}
 SET LR10 LR2 ;;
 {% if y %}INC LR10 {{y}} ;;{% endif %}
 BLT.S LR10 CR0 sy{{y}} ;;
 BGE.S LR10 {{cr.input_hw}}.L sy{{y}} ;;
 SET LR14 LR13 ;;
 {% for x in range(3) %}
 SET LR10 LR1 ;;
 {% if x %}INC LR10 {{x}} ;;{% endif %}
 BLT.S LR10 CR0 sx{{y}}_{{x}} ;;
 BGE.S LR10 {{cr.input_hw}}.H sx{{y}}_{{x}} ;;
 LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
  {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
  {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
  {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
  {{dot()}} ; INC LR14 1 ; B nx{{y}}_{{x}} ;;
 sx{{y}}_{{x}}:
  INC LR5 4 ; INC LR14 1 ;;
 nx{{y}}_{{x}}:
 {% endfor %}
 B ny{{y}} ;;
 sy{{y}}:
 ADD LR5 LR5 {{cr.tail}}.H ;;
 ny{{y}}:
 ADD LR13 LR13 {{cr.row_delta}} {% if y == 2 %}; INC LR11 1{% endif %} ;;
 {% endfor %}
 pixel_done:
{% else %}
ky_loop:
 ADD LR10 LR2 LR8 ; SET LR9 CR0 ; SET LR14 LR13 ;;
 BLT.S LR10 CR0 skip_y ;;
 BGE.S LR10 {{cr.input_hw}}.L skip_y ;;
 {% if 1 < kw <= 4 %}
 {% for x in range(kw) %}
 SET LR10 LR1 ;;
 {% if x %}INC LR10 {{x}} ;;{% endif %}
 BLT.S LR10 CR0 skip_x{{x}} ;;
 BGE.S LR10 {{cr.input_hw}}.H skip_x{{x}} ;;
 {{tap_chunks()}}
 B next_x{{x}} ;;
 skip_x{{x}}:
 ADD LR5 LR5 {{cr.dot_steps}}.H ;;
 next_x{{x}}:
 {% if not loop.last %}INC LR14 {{chunks}} ;;{% endif %}
 {% endfor %}
 {% else %}
kx_loop:
 ADD LR10 LR1 LR9 ; SET LR15 CR0 ;;
 BLT.S LR10 CR0 skip_x ;;
 BGE.S LR10 {{cr.input_hw}}.H skip_x ;;
 {{tap_chunks()}}
 B next_x ;;
skip_x:
 ADD LR5 LR5 {{cr.dot_steps}}.H ;;
next_x:
 INC LR9 1 ; INC LR14 {{chunks}} ; SET LR10 CR0 ;;
 INC LR10 {{kw}} ;;
 BLT.S LR9 LR10 kx_loop ;;
 {% endif %}
 B next_y ;;
skip_y:
 ADD LR5 LR5 {{cr.tail}}.H ;;
next_y:
 INC LR8 1 ; ADD LR13 LR13 {{cr.row_delta}} ;;
 BLT.S LR8 {{cr.kernel_hw}}.L ky_loop ;;
{% endif %}
 {% if not (chunks == 1 and kh == 3 and kw == 3) %}INC LR11 1 ;;{% endif %}
 BLT.S LR11 {{cr.limits}}.H row_pending ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; SET LR11 CR0 ;;
 INC LR3 1 ;;
row_pending:
 INC LR12 1 ;;
 BLT.S LR12 {{cr.limits}}.L channel_loop ;;
 {% for i in range(stride) %}ADD LR7 LR7 {{cr.row_delta}} ;;{% endfor %}
 INC LR2 {{stride}} ; INC LR4 1 ; SET LR9 CR0 ;;
 INC LR9 19 ;;
 BGE.S LR2 {{cr.ends}}.L flush_final ;;
 BLT.S LR4 LR9 y_loop ;;
 SET LR4 CR0 ;;
 BEQ LR11 CR0 y_loop ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; SET LR11 CR0 ;;
 INC LR3 1 ; B y_loop ;;
flush_final:
 BEQ LR11 CR0 group_flushed ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.kernel_hw}}.H {{cr.qf_out0}}.L {{cr.out0}} LR3 ; SET LR11 CR0 ;;
 INC LR3 1 ;;
group_flushed:
 {% if out0_d2 % 19 %}
 {% set missing = (19 * out0_d1 + 127) // 128 - ((out0_d2 % 19) * out0_d1 + 127) // 128 %}
 {% if missing %}
 SET LR9 CR0 ;;
 INC LR9 {{missing}} ;;
 zero_padding:
 ACTIVATE.QUANTIZE identity {{cr.dot_steps}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 INC LR3 1 ; DEC LR9 1 ;;
 BGT.S LR9 CR0 zero_padding ;;
 {% endif %}
 {% endif %}
 {% if stride * chunks > 255 %}INC LR6 255 ;;{% endif %}
 INC LR6 {{stride * chunks if stride * chunks <= 255 else stride * chunks - 255}} ; INC LR1 {{stride}} ;;
 BLT.S LR1 {{cr.ends}}.H x_loop ;;
 HALT ;;
