{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{% set ip = (in0_d3 + 127) // 128 %}
{% set pitch = (out0_d3 + 127) // 128 %}
{% set vector = stride == 1 and out0_d3 <= in0_d3 and kw - 1 - padding <= 3 %}
{% set extra = cin > 128 and not (cin == groups == cout) %}
{% set pipeline = vector and pitch > 1 and kw == 3 and padding == 1 and not extra %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set qt = cr.limits ~ '.H' %}
{% set groups_out = (out0_d1 + 127) // 128 %}

{% macro bias_init() %}
 SET LR11 CR0 ;;
 INC LR11 130 ; LD.MASK LR11 {{cr.masks}} ;;
 LD.MULT R0 LR2 {{cr.weights}} ; ADD LR6 LR2 CR1 ;;
 MULT.EE LR0 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{cr.weights}} ;;
 MULT.EE LR0 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR6 1 ;;
{% endmacro %}

{% macro store_tile() %}
 INC LR1 1 ; ACTIVATE.QUANTIZE relu {{full}} {{qt}} {{cr.tile}} LR1 ;;
{% endmacro %}

{% macro piped_channels(tag, left, right) %}
 {% if left %}SUB LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR13 ;;{% endif %}
 LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; SET LR15 CR0 ;;
pipe_{{tag}}:
 DEC LR15 1 ; INC LR6 1{% if not left %} ; SET LR14 CR1{% endif %} ; LD.MULT R1 LR6 {{cr.weights}} ; MULT.RC.VE LR15 LR0 0 {{'LR0' if left else 'LR14'}} {{full}} {{qi}} ; ACC.ADD ;;
 {% if right %}ADD LR11 LR9 CR1 ;{% endif %} MULT.RC.VE LR15 LR12 0 {{'LR0' if left else 'LR14'}} {{full}} {{qi}} ; ACC.ADD{% if right %} ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR12{% endif %} ; BEQ LR6 LR10 pipe_tail_{{tag}} ;;
 {% for last in [false, true] %}
 {% if last %}pipe_tail_{{tag}}:{% endif %}
 INC LR15 2 ; SET LR11 CR1{% if not last %} ; ADD LR9 LR9 {{cr.plane}}.L{% endif %} ; MULT.RC.VE LR15 LR11 2 LR0 {{full}} {{qi}} ; ACC.ADD ;;
 ADD LR11 LR12 CR1{% if not last and left %} ; SUB LR14 LR9 CR1 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR13{% endif %} ; MULT.RC.VE LR15 LR11 2 LR0 {{full}} {{qi}} ; ACC.ADD ;;
 DEC LR15 1 ; SET LR11 CR1 ; INC LR6 1 ; MULT.RC.VE LR15 LR11 1 LR0 {{full}} {{qi}} ; ACC.ADD{% if not last %} ; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
 ADD LR11 LR12 CR1 ; MULT.RC.VE LR15 LR11 1 LR0 {{full}} {{qi}} ; ACC.ADD{% if not last %} ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; B pipe_{{tag}}{% endif %} ;;
 {% endfor %}
{% endmacro %}

{% macro stencil(tag, left, right, last=false) %}
 {{bias_init()}}
 SET LR11 CR0 ;;
 INC LR11 {{129 if right else 128}} ; LD.MASK LR11 {{cr.masks}} ;;
 SET LR7 LR3 ; ADD LR8 LR4 LR5 ;;
vy_{{tag}}:
 BLT.S LR7 CR0 vskip_{{tag}} ; SET LR9 LR8 ; ADD LR10 LR6 {{cr.coeff_step}}.H ;;
 BGE.S LR7 {{cr.input_hw}}.L vskip_{{tag}} ;;
 LD.MULT R0 LR6 {{cr.weights}} ; DEC LR10 {{2 if extra else 1}} ;;
 {% if pipeline %}
 {{piped_channels(tag, left, right)}}
 {% else %}
vc_{{tag}}:
 {% if left and padding %}
 SUB LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR13 ;;
 {% endif %}
 LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; {{'SUB LR15 LR0 CR1' if padding == 1 else 'SET LR15 CR0'}} ;;
 {% if right and padding == 0 and kw > 1 %}
 ADD LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR12 ;;
 {% endif %}
 {% if padding > 1 %}DEC LR15 {{padding}} ;;{% endif %}
 {% for x in range(kw) %}
 {% set dx = x - padding %}
 {% set cut = dx < 0 and not left and right %}
 {% if cut and not loop.first %}INC LR15 1 ;;{% endif %}
 {{'SET LR11 CR0' if loop.first else 'DEC LR11 127'}} ; {% if cut %}SUB LR14 LR0 LR15 ; {% elif not loop.first %}INC LR15 1 ; {% endif %}MULT.RC.VE LR15 LR11 {{x}} {{'LR14' if cut else 'LR0'}} {{full}} {{qi}} ; ACC.ADD{% if loop.first %} ; INC LR6 1 ; LD.MULT R1 LR6 {{cr.weights}}{% endif %} ;;
 INC LR11 128 ; MULT.RC.VE LR15 LR11 {{x}} {{'LR14' if cut else 'LR0'}} {{full}} {{qi}} ; ACC.ADD{% if loop.first and right and padding and kw > padding + 1 %} ; ADD LR14 LR9 CR1 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR12{% endif %}{% if loop.last and not extra %} ; INC LR6 1 ; ADD LR9 LR9 {{cr.plane}}.L ; LD.MULT R0 LR6 {{cr.weights}} ; BLT.S LR6 LR10 vc_{{tag}}{% endif %} ;;
 {% if extra %}
 ADD LR11 LR6 CR1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
 SET LR11 CR0 ;;
 {% if x %}INC LR11 {{x}} ;;{% endif %}
 MULT.RC.VE LR15 LR11 {{x}} {{'LR14' if cut else 'LR0'}} {{full}} {{qi}} ; ACC.ADD{% if loop.last %} ; INC LR6 2 ; ADD LR9 LR9 {{cr.plane}}.L ; LD.MULT R0 LR6 {{cr.weights}} ; BLT.S LR6 LR10 vc_{{tag}}{% endif %} ;;
 {% if not loop.last %}
 SUB LR11 LR6 CR1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
 SET LR11 CR0 ;;
 {# The next tap expects the previous tap's scalar index plus 128. #}
 INC LR11 {{128 + x}} ;;
 {% endif %}
 {% endif %}
 {% endfor %}
 {% endif %}
 B vnext_{{tag}} ;;
vskip_{{tag}}:
 SET LR6 LR10 ;;
vnext_{{tag}}:
 INC LR7 1 ; ADD LR8 LR8 {{cr.pitch}}.L ; SET LR11 LR3 ;;
 INC LR11 {{kh}} ;;
 BLT.S LR7 LR11 vy_{{tag}} ;;
 {{store_tile()}}
{% endmacro %}

 SET LR0 CR0 ; SET LR4 {{cr.pitch}}.H ; SET LR3 CR0 ;;
 DEC LR3 {{padding}} ;;
output_y:
 SET LR5 CR0 ;;
output_tile:
 SET LR1 CR0 ; SET LR2 CR0 ;;
 DEC LR1 1 ;;
{% if vector %}
 SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR12 128 ; INC LR13 192 ;;
 ADD LR13 LR13 LR13 ;;
{% endif %}
channel:
{% if vector %}
 {% if pitch > 1 %}BNE LR5 CR0 nonfirst ;;{% endif %}
 {{stencil('first', false, ip > 1, pitch == 1)}}
 {% if pitch > 1 %}
 B channel_end ;;
nonfirst:
 {% if pitch > 2 %}
 SET LR14 CR0 ;;
 INC LR14 {{pitch - 1}} ;;
 BEQ LR5 LR14 last_tile ;;
 {{stencil('middle', true, true)}}
 B channel_end ;;
last_tile:
 {% endif %}
 {{stencil('last', true, ip > pitch, true)}}
 {% endif %}
{% else %}
 SET LR14 CR0 ;;
 {{bias_init()}}
output_x:
 SET LR6 LR2 ; SET LR7 LR3 ; SET LR8 LR4 ;;
 INC LR6 2 ;;
tap_y:
 BLT.S LR7 CR0 skip_y ; SET LR9 LR8 ; ADD LR10 LR6 {{cr.coeff_step}}.H ;;
 BGE.S LR7 {{cr.input_hw}}.L skip_y ;;
input_channel:
 LD.MULT R0 LR6 {{cr.weights}} ; SET LR13 LR5 ;;
 {% for bit in range(7) %}ADD LR13 LR13 LR13 ;;{% endfor %}
 ADD LR13 LR13 LR14 ;;
 {% if stride == 2 %}ADD LR13 LR13 LR13 ;;{% endif %}
 DEC LR13 {{padding}} ;;
 INC LR6 1 ; LD.MULT R1 LR6 {{cr.weights}} ;;
 {% for x in range(kw) %}
 BLT.S LR13 CR0 skip_x_{{x}} ; SET LR11 LR9 ;;
 BGE.S LR13 {{cr.input_hw}}.H skip_x_{{x}} ; SET LR12 LR13 ;;
locate_{{x}}:
 BLT.S LR12 {{cr.plane}}.H load_{{x}} ;;
 DEC LR12 128 ; INC LR11 1 ; B locate_{{x}} ;;
load_{{x}}:
 LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; SET LR15 CR0 ;;
 LD.MASK LR12 {{cr.masks}} ;;
 {% if x %}INC LR15 {{x}} ;;{% endif %}
 MULT.RC.VE LR0 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR14 {{full}} ;;
 INC LR15 128 ; MULT.RC.VE LR0 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR14 {{full}} ;;
 {% if extra %}
 ADD LR11 LR6 CR1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
 DEC LR15 128 ; MULT.RC.VE LR0 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR14 {{full}} ; SUB LR11 LR6 CR1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
 {% endif %}
skip_x_{{x}}:
 INC LR13 1 ;;
 {% endfor %}
 INC LR6 {{2 if extra else 1}} ; ADD LR9 LR9 {{cr.plane}}.L ;;
 BLT.S LR6 LR10 input_channel ;;
 B next_y ;;
skip_y:
 SET LR6 LR10 ;;
next_y:
 INC LR7 1 ; ADD LR8 LR8 {{cr.pitch}}.L ; SET LR11 LR3 ;;
 INC LR11 {{kh}} ;;
 BLT.S LR7 LR11 tap_y ;;
 INC LR14 1 ;;
 BLT.S LR14 {{cr.plane}}.H output_x ;;
 {{store_tile()}}
{% endif %}
channel_end:
 ADD LR4 LR4 {{cr.dw_step}}.L ; ADD LR2 LR2 {{cr.coeff_step}}.L ; SET LR11 CR0 ;;
 {% for n in range(0, out0_d1 - 1, 255) %}INC LR11 {{[255, out0_d1 - 1 - n] | min}} ;;{% endfor %}
 BLT.S LR1 LR11 channel ;;
 {% if cin == groups == cout %}
 {% for n in range(0, ip * cout, 255) %}DEC LR4 {{[255, ip * cout - n] | min}} ;;{% endfor %}
 {% endif %}

 {# Convert the tile's spatial origin to an output row number. #}
 SET LR6 LR3 ;;
 INC LR6 {{padding}} ; SET LR7 CR0 ;;
 {% for bit in range(13, -1, -1) %}
 {% set factor = out0_d3 * groups_out %}
 {% if factor >= 2**(bit+1) %}ADD LR7 LR7 LR7 ;;{% endif %}
 {% if (factor // 2**bit) % 2 %}ADD LR7 LR7 LR6 ;;{% endif %}
 {% endfor %}
 {% if stride == 2 %}
 {# The y counter is in source coordinates; accumulate half as many row strides. #}
 SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 {% for n in range(0, out0_d3 * groups_out, 255) %}INC LR9 {{[255, out0_d3 * groups_out - n] | min}} ;;{% endfor %}
 BEQ LR6 CR0 y_address_ready ;;
y_address:
 ADD LR7 LR7 LR9 ; INC LR8 2 ;;
 BLT.S LR8 LR6 y_address ;;
y_address_ready:
 {% endif %}
 SET LR6 LR5 ;;
 {% for bit in range(7) %}ADD LR6 LR6 LR6 ;;{% endfor %}
 {% for n in range(groups_out) %}ADD LR7 LR7 LR6 ;;{% endfor %}
 DEC LR7 1 ; SET LR14 CR0 ;;
 INC LR14 130 ; LD.MASK LR14 {{cr.masks}} ;;
 SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 INC LR10 128 ; INC LR11 {{pitch - 1}} ;;
 BNE LR5 LR11 gather_pixel ;;
 SET LR10 CR0 ;;
 INC LR10 {{(out0_d3 - 1) % 128 + 1}} ;;
gather_pixel:
 SET LR9 CR0 ; SET LR12 CR0 ;;
 {% for g in range(groups_out) %}
 {% set count = [128, out0_d1 - g * 128] | min %}
 SET LR13 CR0 ; SET LR14 CR0 ; DEC LR12 1 ;;
 {% if count > 1 %}
 {% if count > 2 %}INC LR13 {{count - 2}} ;;{% else %}SET LR13 CR0 ;;{% endif %}
 {% endif %}
 LD.MULT R0 LR9 {{cr.tile}} ;;
 {% if count > 1 %}
gather_channel_{{g}}:
 MULT.EE LR8 CR1 7 LR14 {{full}} {{qt}} ; AGG.SUM.FIRST LR12 {{cr.dw_step}}.H ; INC LR12 1 ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.tile}} ; BLT.S LR12 LR13 gather_channel_{{g}} ;;
 {% endif %}
 MULT.EE LR8 CR1 7 LR14 {{full}} {{qt}} ; AGG.SUM.FIRST LR12 {{cr.dw_step}}.H ; INC LR12 1 ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0}} {{tail if loop.last else full}} {{qo}} {{cr.out0}} LR7 ;;
 {% if not loop.last %}INC LR9 1 ; SET LR12 CR0 ;;{% endif %}
 {% endfor %}
 INC LR8 1 ;;
 BLT.S LR8 LR10 gather_pixel ;;
 INC LR5 1 ; BLT.S LR5 LR11 output_tile ;;
 INC LR3 {{stride}} ; ADD LR4 LR4 {{cr.pitch}}.L ;;
{% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
 BLT.S LR3 {{cr.limits}}.L output_y ;;
 HALT ;;
