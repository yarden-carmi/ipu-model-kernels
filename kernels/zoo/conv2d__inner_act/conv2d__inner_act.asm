{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{% set ip = (in0_d3 + 127) // 128 %}
{% set pitch = (out0_d3 + 127) // 128 %}
{% set pack = 1 %}
{% set vector = pack == 1 and stride == 1 and out0_d3 <= in0_d3 and kw - 1 - padding <= 3 %}
{% set pipeline = vector and kw == 3 and (padding == 0 or (padding == 1 and pitch > 1)) %}

{% macro bias_init() %}
 SET LR11 CR0 ;;
 INC LR11 130 ; LD.MASK LR11 {{cr.masks}} ;;
 LD.MULT R0 LR2 {{cr.weights}} ; ADD LR6 LR2 CR1 ;;
 MULT.EE LR0 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{cr.weights}} ;;
 MULT.EE LR0 CR1 7 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR6 1 ;;
{% endmacro %}

{% macro store(ds) %}
 INC LR1 1 ;;
 ADD LR11 LR1 LR1 ; SET LR14 CR0 ;;
 ADD LR11 LR11 LR1 ;;
 ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.tmp}} LR11 ; INC LR14 129 ; LD.MASK LR14 {{cr.masks}} ;;
 LD.MULT R0 LR11 {{cr.tmp}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.SUB ; INC LR11 1 ;;
 ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.tmp}} LR11 ;;
 LD.MULT R0 LR11 {{cr.tmp}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.SUB ; INC LR11 1 ;;
 ACTIVATE.QUANTIZE identity {{ds}} {{cr.qf_out0}}.L {{cr.tmp}} LR11 ;;
{% endmacro %}

{# Consume the right halo first. Its slot can then be refilled while
   computing the center tap, which needs only one coefficient digit. #}
{% macro piped_unpadded(tag, right) %}
 {% if right %}ADD LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR12 ;;{% endif %}
 LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; SET LR15 CR1 ;;
pipe_{{tag}}:
 INC LR15 1 ; INC LR6 1 ; LD.MULT R1 LR6 {{cr.weights}} ; MULT.RC.VE LR15 LR15 2 LR0 {{full}} {{qi}} ; ACC.ADD ;;
  ADD LR11 LR12 LR15 ; ADD LR9 LR9 {{cr.plane}}.L ; MULT.RC.VE LR15 LR11 2 LR0 {{full}} {{qi}} ; ACC.ADD ; BEQ LR6 LR10 pipe_tail_{{tag}} ;;
 {% for last in [false, true] %}
 {% if last %}pipe_tail_{{tag}}:{% endif %}
  DEC LR15 1 ; INC LR6 1 ; MULT.RC.VE LR15 LR15 1 LR0 {{full}} {{qi}} ; ACC.ADD ;;
  ADD LR11 LR12 LR15 ; MULT.RC.VE LR15 LR11 1 LR0 {{full}} {{qi}} ; ACC.ADD{% if not last and right %} ; ADD LR14 LR9 CR1 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR12{% endif %} ;;
  MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if not last %} ; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
 MULT.RC.VE LR0 LR12 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if not last %} ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; B pipe_{{tag}}{% endif %} ;;
 {% endfor %}
{% endmacro %}

{% macro piped_channels(tag, left, right) %}
 {% if padding == 0 %}
 {{piped_unpadded(tag, right)}}
 {% else %}
 {% if left %}SUB LR11 LR9 CR1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR13 ;;{% endif %}
 LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; SET LR15 CR0 ;;
pipe_{{tag}}:
 DEC LR15 1 ; INC LR6 1{% if not left %} ; SET LR14 CR1{% endif %} ; LD.MULT R1 LR6 {{cr.weights}} ; MULT.RC.VE LR15 LR0 0 {{'LR0' if left else 'LR14'}} {{full}} {{qi}} ; ACC.ADD ;;
  {% if right %}ADD LR11 LR9 CR1 ;{% endif %} ADD LR9 LR9 {{cr.plane}}.L ; MULT.RC.VE LR15 LR12 0 {{'LR0' if left else 'LR14'}} {{full}} {{qi}} ; ACC.ADD{% if right %} ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR12{% endif %} ; BEQ LR6 LR10 pipe_tail_{{tag}} ;;
 {% for last in [false, true] %}
  {% if last %}pipe_tail_{{tag}}:{% endif %}
  INC LR15 2 ; ADD LR11 LR15 CR1 ; MULT.RC.VE LR15 LR11 2 LR0 {{full}} {{qi}} ; ACC.ADD{% if not last and left %} ; SUB LR14 LR9 CR1 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR13{% endif %} ;;
  INC LR6 1 ; ADD LR11 LR12 CR1 ; MULT.RC.VE LR0 LR15 1 LR0 {{full}} {{qi}} ; ACC.ADD{% if not last %} ; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
  MULT.RC.VE LR0 LR11 1 LR0 {{full}} {{qi}} ; ACC.ADD ;;
  DEC LR15 1 ; MULT.RC.VE LR15 LR11 2 LR0 {{full}} {{qi}} ; ACC.ADD{% if not last %} ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; B pipe_{{tag}}{% endif %} ;;
 {% endfor %}
 {% endif %}
{% endmacro %}

{% macro stencil(tag, left, right, last=false) %}
 {{bias_init()}}
 SET LR11 CR0 ;;
 INC LR11 {{129 if right else 128}} ; LD.MASK LR11 {{cr.masks}} ;;
 SET LR7 LR3 ; ADD LR8 LR4 LR5 ;;
vy_{{tag}}:
 BLT.S LR7 CR0 vskip_{{tag}} ; SET LR9 LR8 ; ADD LR10 LR6 {{cr.coeff_step}}.H ;;
 BLT.S LR7 {{cr.input_hw}}.L vvalid_{{tag}} ;;
vskip_{{tag}}:
 SET LR6 LR10 ; B vnext_{{tag}} ;;
vvalid_{{tag}}:
 LD.MULT R0 LR6 {{cr.weights}} ; DEC LR10 1 ;;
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
 INC LR11 128 ; MULT.RC.VE LR15 LR11 {{x}} {{'LR14' if cut else 'LR0'}} {{full}} {{qi}} ; ACC.ADD{% if loop.first and right and padding and kw > padding + 1 %} ; ADD LR14 LR9 CR1 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR12{% endif %}{% if loop.last %} ; INC LR6 1 ; ADD LR9 LR9 {{cr.plane}}.L ; LD.MULT R0 LR6 {{cr.weights}} ; BLT.S LR6 LR10 vc_{{tag}}{% endif %} ;;
 {% endfor %}
 {% endif %}
vnext_{{tag}}:
 INC LR7 1 ; ADD LR8 LR8 {{cr.pitch}}.L ; SET LR11 LR3 ;;
 INC LR11 {{kh}} ;;
 BLT.S LR7 LR11 vy_{{tag}} ;;
 {{store(tail if last else full)}}
 INC LR5 1 ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 DEC LR1 1 ; SET LR4 CR0 ;;
 {% for p in range(padding) %}SUB LR4 LR4 {{cr.pitch}}.L ;;{% endfor %}
{% if vector %}
 SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR12 128 ; INC LR13 192 ;;
 ADD LR13 LR13 LR13 ;;
{% endif %}
channel:
 SET LR3 CR0 ;;
 DEC LR3 {{padding}} ;;
 {% if pack > 1 %}SET LR14 CR0 ; {{bias_init()}}{% endif %}
output_y:
{% if vector %}
 SET LR5 CR0 ;;
 {{stencil('first', false, ip > 1, pitch == 1)}}
 {% if pitch > 2 %}
middle:
 {{stencil('middle', true, true)}}
 SET LR14 CR0 ;;
 INC LR14 {{pitch - 1}} ;;
 BLT.S LR5 LR14 middle ;;
 {% endif %}
 {% if pitch > 1 %}{{stencil('last', true, ip > pitch, true)}}{% endif %}
{% else %}
 SET LR5 CR0 ;;
 DEC LR5 {{padding}} ;;
 {% if pack == 1 %}
output_row:
 SET LR14 CR0 ;;
 {{bias_init()}}
 {% endif %}
output_x:
 SET LR6 LR2 ; SET LR7 LR3 ; SET LR8 LR4 ;;
 INC LR6 2 ;;
tap_y:
 BLT.S LR7 CR0 skip_y ; SET LR9 LR8 ; ADD LR10 LR6 {{cr.coeff_step}}.H ;;
 BGE.S LR7 {{cr.input_hw}}.L skip_y ;;
input_channel:
 LD.MULT R0 LR6 {{cr.weights}} ; SET LR13 LR5 ;;
 INC LR6 1 ; LD.MULT R1 LR6 {{cr.weights}} ;;
 {% if ip == 1 %}LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ;;{% endif %}
 {% for x in range(kw) %}
 {% if ip == 1 %}
 BLT.S LR13 CR0 skip_x_{{x}} ; SET LR15 CR0 ;;
 BGE.S LR13 {{cr.input_hw}}.H skip_x_{{x}} {% if x %}; INC LR15 {{x}}{% endif %} ;;
 LD.MASK LR13 {{cr.masks}} ;;
 {% else %}
 BLT.S LR13 CR0 skip_x_{{x}} ; SET LR11 LR9 ;;
 BGE.S LR13 {{cr.input_hw}}.H skip_x_{{x}} ; SET LR12 LR13 ;;
locate_{{x}}:
 BLT.S LR12 {{cr.plane}}.H load_{{x}} ;;
 DEC LR12 128 ; INC LR11 1 ; B locate_{{x}} ;;
load_{{x}}:
 LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; SET LR15 CR0 ;;
 LD.MASK LR12 {{cr.masks}} ;;
 {% if x %}INC LR15 {{x}} ;;{% endif %}
 {% endif %}
 MULT.RC.VE LR0 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR14 {{full}} ;;
 INC LR15 128 ; MULT.RC.VE LR0 LR15 0 LR0 {{full}} {{qi}} ; AGG.SUM LR14 {{full}} ;;
skip_x_{{x}}:
 INC LR13 1 ;;
 {% endfor %}
 INC LR6 1 ; ADD LR9 LR9 {{cr.plane}}.L ;;
 BLT.S LR6 LR10 input_channel ;;
 B next_y ;;
skip_y:
 SET LR6 LR10 ;;
next_y:
 INC LR7 1 ; ADD LR8 LR8 {{cr.pitch}}.L ; SET LR11 LR3 ;;
 INC LR11 {{kh}} ;;
 BLT.S LR7 LR11 tap_y ;;
 INC LR14 1 ; INC LR5 {{stride}} ;;
 {% if pack > 1 %}
 BLT.S LR5 {{cr.limits}}.H output_x ; SET LR12 CR0 ;;
 INC LR12 {{pack * out0_d3}} ;;
 BEQ LR14 LR12 finish_pack ; SET LR12 LR3 ;;
 INC LR12 {{stride}} ;;
 BLT.S LR12 {{cr.limits}}.L advance_y ;;
 {{store(tail)}}
 B advance_y ;;
 finish_pack:
  {{store(full)}}
 SET LR14 CR0 ;;
 {{bias_init()}}
 advance_y:
 {% else %}
 BGE.S LR5 {{cr.limits}}.H finish_y ;;
 BLT.S LR14 {{cr.plane}}.H output_x ;;
 {{store(full)}}
 B output_row ;;
finish_y:
 {{store(tail)}}
 {% endif %}
{% endif %}
 INC LR3 {{stride}} ; ADD LR4 LR4 {{cr.pitch}}.L ;;
{% if stride == 2 %}ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
 BLT.S LR3 {{cr.limits}}.L output_y ;;
 SUB LR4 LR4 {{cr.rewind}} ; ADD LR2 LR2 {{cr.coeff_step}}.L ;;
  SET LR11 CR0 ; SET LR14 CR0 ;;
  {% for i in range(0, cout, 255) %}INC LR14 {{[255, cout-i]|min}} ;;{% endfor %}
channel_limit:
  ADD LR11 LR11 {{cr.coeff_step}}.L ; DEC LR14 1 ; BNE LR14 CR1 channel_limit ;;
  BLT.S LR2 LR11 channel ;;
  {# Transpose the computed width-major planes into height-major rows. #}
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
  SET LR3 CR0 ; DEC LR2 1 ;;
  LD.MASK LR0 {{cr.masks}} ;;
transpose_channel:
  SET LR4 CR0 ;;
transpose_x:
  SET LR5 CR0 ; SET LR6 CR0 ;;
transpose_block:
  SET LR7 CR0 ;;
transpose_y:
  {# LR8 is the source row; LR9 is its lane. #}
  SET LR8 LR0 ; SET LR9 CR0 ; SET LR10 LR5 ;;
  {% if pack > 1 %}
  SET LR11 CR0 ;;
transpose_div:
  BLT.S LR10 {{cr.plane}}.H transpose_div_done ;;
  DEC LR10 128 ; INC LR11 1 ; B transpose_div ;;
transpose_div_done:
  {% else %}
  SET LR11 LR10 ; SET LR10 CR0 ;;
  {% endif %}
  {# Source row and lane are computed from y/pack and x/pitch. #}
  {% if pack > 1 %}
  {# For packed rows, LR5 tracks y and LR6 tracks the packed slot. #}
  ADD LR8 LR8 LR6 ;;
  {% else %}
  {% for p in range(pitch) %}ADD LR8 LR8 LR5 ;;{% endfor %}
  {% endif %}
  SET LR10 LR4 ;;
{% for i in range(pitch - 1) %}
   BLT.S LR10 {{cr.plane}}.H transpose_xdone ;;
   DEC LR10 128 ; INC LR8 1 ;;
{% endfor %}
transpose_xdone:
  {% if pack > 1 %}ADD LR10 LR10 LR3 ;;{% endif %}
   SET LR11 LR8 ; ADD LR8 LR8 LR8 ;;
   ADD LR8 LR8 LR11 ;;
  LD.MULT R0 LR8 {{cr.tmp}} ;;
  MULT.EE LR10 CR1 0 LR9 {{full}} {{cr.qf_out0}}.L ; AGG.SUM.FIRST LR7 {{full}} ; INC LR8 1 ; LD.MULT R0 LR8 {{cr.tmp}} ;;
  MULT.EE LR10 CR1 0 LR9 {{full}} {{cr.qf_out0}}.L ; AGG.SUM LR7 {{full}} ; INC LR8 1 ; LD.MULT R0 LR8 {{cr.tmp}} ;;
   MULT.EE LR10 CR1 0 LR9 {{full}} {{cr.qf_out0}}.L ; AGG.SUM LR7 {{full}} ; INC LR5 1 ;;
  INC LR7 1 ;;
  {% if pack > 1 %}
  INC LR3 {{out0_d3}} ;;
  SET LR11 CR0 ;; INC LR11 {{pack * out0_d3}} ;;
  BLT.S LR3 LR11 transpose_slot_done ;;
  SET LR3 CR0 ; INC LR6 1 ;;
transpose_slot_done:
  {% endif %}
  SET LR11 CR0 ;; INC LR11 128 ;;
  BGE.S LR7 LR11 transpose_store ;;
  SET LR11 CR0 ;; {% for i in range(0, out0_d2, 255) %}INC LR11 {{[255,out0_d2-i]|min}} ;;{% endfor %}
  BLT.S LR5 LR11 transpose_y ;;
transpose_store:
  SET LR11 CR0 ;; {% for i in range(0, out0_d2, 255) %}INC LR11 {{[255,out0_d2-i]|min}} ;;{% endfor %}
  BLT.S LR5 LR11 transpose_store_full ;;
  ACTIVATE.QUANTIZE {{act_out0}} {{cr.pitch}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; B transpose_next ;;
transpose_store_full:
  ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; B transpose_block ;;
transpose_next:
  INC LR4 1 ; SET LR3 CR0 ;;
  SET LR11 CR0 ;; {% for i in range(0, out0_d3, 255) %}INC LR11 {{[255,out0_d3-i]|min}} ;;{% endfor %}
  BLT.S LR4 LR11 transpose_x ;;
  SET LR11 CR0 ;; {% for i in range(0, (out0_d2 + pack - 1)//pack, 255) %}INC LR11 {{[255, (out0_d2 + pack - 1)//pack-i]|min}} ;;{% endfor %}
  {% for p in range(pitch) %}ADD LR0 LR0 LR11 ;;{% endfor %}
  INC LR1 1 ; SET LR11 CR0 ;; {% for i in range(0, cout, 255) %}INC LR11 {{[255,cout-i]|min}} ;;{% endfor %}
  BLT.S LR1 LR11 transpose_channel ;;
 HALT ;;
