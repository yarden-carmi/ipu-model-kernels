{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set same3 = stride == 1 and padding == 1 and in0_d3 == out0_d3 %}
{% macro dot(bias=false, first=false) %}
{% if bias %}MULT.EE LR0 CR1 0 LR0 {{cr.full}}.H {{qi}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR11 {{cr.full}}.H{% else %}MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}}{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 SET LR12 CR0 ;;
 DEC LR4 1 ;;
channel_loop:
 SET LR2 CR0 ; SET LR7 {{cr.origin}} ; SET LR11 CR0 ;;
 SET LR15 CR0 ;;
 {% if padding %}DEC LR2 {{padding}} ;;{% endif %}
y_loop:
 SET LR1 CR0 ; SET LR6 LR7 ;;
 {% if padding %}DEC LR1 {{padding}} ;;{% endif %}
x_loop:
 SET LR5 LR4 ; SET LR8 CR0 ; SET LR13 LR6 ;;
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true,true)}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot(true)}} ;;
{% if chunks == 1 and kh == 3 and kw == 3 %}
{% for y in range(3) %}
 {% set ylow = y < padding %}
 {% set yhigh = (out0_d2 - 1) * stride - padding + y >= in0_d2 %}
 {% if ylow or yhigh %}
 SET LR10 LR2 ;;
 {% if y %}INC LR10 {{y}} ;;{% endif %}
 {% if ylow %}BLT.S LR10 CR0 sy{{y}} ;;{% endif %}
 {% if yhigh %}BGE.S LR10 {{cr.input_hw}}.L sy{{y}} ;;{% endif %}
 {% endif %}
 SET LR14 LR13 ;;
 {% for x in range(3) %}
 {% set low = x < padding %}
 {% set high = (out0_d3 - 1) * stride - padding + x >= in0_d3 %}
 {% if same3 %}
 {% if x == 0 %}BLT.S LR1 CR0 sx{{y}}_{{x}} ;;{% endif %}
 {% if x == 2 %}BGE.S LR1 {{cr.tail}}.L sx{{y}}_{{x}} ;;{% endif %}
 {% elif low or high %}
 SET LR10 LR1 ;;
 {% if x %}INC LR10 {{x}} ;;{% endif %}
 {% if low %}BLT.S LR10 CR0 sx{{y}}_{{x}} ;;{% endif %}
 {% if high %}BGE.S LR10 {{cr.input_hw}}.H sx{{y}}_{{x}} ;;{% endif %}
 {% endif %}
 LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; INC LR14 1 {% if low or high %}; B nx{{y}}_{{x}}{% endif %} ;;
 {% if low or high %}
 sx{{y}}_{{x}}:
 INC LR5 2 ; INC LR14 1 ;;
 nx{{y}}_{{x}}:
 {% endif %}
 {% endfor %}
 {% if ylow or yhigh %}
 B ny{{y}} ;;
 sy{{y}}:
 ADD LR5 LR5 {{cr.tail}}.H ;;
 ny{{y}}:
 {% endif %}
 ADD LR13 LR13 {{cr.row_delta}} ;;
{% endfor %}
{% else %}
ky_loop:
 ADD LR10 LR2 LR8 ; SET LR9 CR0 ; SET LR14 LR13 ;;
 BLT.S LR10 CR0 skip_y ;;
 BGE.S LR10 {{cr.input_hw}}.L skip_y ;;
kx_loop:
 ADD LR10 LR1 LR9 ;;
 BLT.S LR10 CR0 skip_x ;;
 BGE.S LR10 {{cr.input_hw}}.H skip_x ;;
 SUB LR10 LR14 CR1 ;;
{% for chunk in range(chunks) %}
 LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; INC LR10 1 ;;
 LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ; LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
 {{dot()}} ;;
{% endfor %}
 B next_x ;;
skip_x:
 INC LR5 {{2 * chunks}} ;;
next_x:
 INC LR9 1 ; INC LR14 {{chunks}} ;;
 BLT.S LR9 {{cr.kernel_hw}}.H kx_loop ;;
 B next_y ;;
skip_y:
 ADD LR5 LR5 {{cr.tail}}.H ;;
next_y:
 INC LR8 1 ; ADD LR13 LR13 {{cr.row_delta}} ;;
 BLT.S LR8 {{cr.kernel_hw}}.L ky_loop ;;
{% endif %}
 INC LR11 1 ;;
 BLT.S LR11 {{cr.limits}}.H row_pending ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; SET LR11 CR0 ;;
 INC LR3 1 ;;
row_pending:
 {% for i in range(stride) %}INC LR6 {{chunks}} ;;{% endfor %}
 INC LR1 {{stride}} ;;
 BLT.S LR1 {{cr.ends}}.H x_loop ;;
 BEQ LR15 CR0 first_scan ;;
 {% if 2 * out0_d3 % 128 %}ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.pair_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 INC LR3 1 ;;{% endif %}
 SET LR11 CR0 ; SET LR15 CR0 ; B advance_y ;;
first_scan:
 SET LR15 CR1 ;;
advance_y:
 {% for i in range(stride) %}ADD LR7 LR7 {{cr.row_delta}} ;;{% endfor %}
 INC LR2 {{stride}} ;;
 BLT.S LR2 {{cr.ends}}.L y_loop ;;
 {% if out0_d2 % 2 %}
 {% if out0_d3 % 128 %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.pair_tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 INC LR3 1 ;;
 {% endif %}
 {% set empty = (2*out0_d3+127)//128 - (out0_d3+127)//128 %}
 {% if empty %}
 MULT.EE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 {% for row in range(empty - 1) %}
 INC LR3 1 ; ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 {% endfor %}
 INC LR3 1 ;;
 {% endif %}
 {% endif %}
 SET LR4 LR5 ; INC LR12 1 ;;
 BLT.S LR12 {{cr.limits}}.L channel_loop ;;
 HALT ;;
