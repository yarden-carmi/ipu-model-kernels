{% set packed = in0_d3 == 64 %}
{% set ix = (in0_d3 + 127)//128 %}
{% set halves = (out0_d3*stride+127)//128 %}
{% set digits = 3 if groups > 1 and stride == 1 else 2 %}
{% set samples = 32 if act_out0 == 'hardswish' else 16 %}
{% set short = packed and stride == 2 and cin == groups %}
{% set ds = cr.store_ds ~ '.L' %}
{% set tail = cr.store_ds ~ '.H' %}
{% set q = cr.qf_weights ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro shift(r,n) %}
{% if n %}{{'INC' if n>0 else 'DEC'}} {{r}} {{n|abs}} ;;{% endif %}
{% endmacro %}
{% macro taps(y,slot,mask) %}
 SET LR10 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR7 {{cr.weights}} ;;
 INC LR10 {{slot-padding}} ; INC LR7 1 ; INC LR11 128 ; LD.MULT R1 LR7 {{cr.weights}} ;;
 {% for x in range(kw) %}
 DEC LR11 {{128 if loop.first else 127}} {% if not loop.first %}; INC LR10 1{% endif %} ; MULT.RC.VE LR10 LR11 {{x}} LR0 {{ds}} {{q}} ; ACC.ADD ;;
 INC LR11 128 ; MULT.RC.VE LR10 LR11 {{x}} LR0 {{ds}} {{q}} ; ACC.ADD {% if loop.last %}; INC LR7 1 {% if digits == 3 %}; LD.MULT R0 LR7 {{cr.weights}}{% endif %}{% endif %} ;;
 {% endfor %}
 {% if digits == 3 %}
 DEC LR10 {{kw-1}} ; SET LR11 CR0 ;;
 {% for x in range(kw) %}
 MULT.RC.VE LR10 LR11 {{x}} LR0 {{ds}} {{q}} ; ACC.ADD {% if not loop.first %}; INC LR10 1 ; INC LR11 1{% endif %}{% if loop.last %}; INC LR7 1{% endif %} ;;
 {% endfor %}
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
 DEC LR15 1 ; INC LR2 7 ; DEC LR1 1 ;;
{% for i in range(5) %}
 LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
channel:
 SET LR4 CR0 ;;
row:
 SET LR5 CR0 ;;
chunk:
 SET LR7 LR2 ; ADD LR6 LR3 LR5 ; LD.MASK LR5 {{cr.masks}} ;;
 LD.MULT R0 LR2 {{cr.weights}} ;;
 MULT.VE LR0 CR1 7 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}} ;;
 MULT.VE LR0 CR1 7 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR7 1 ;;
input_channel:
 SET LR8 LR4 ; SET LR9 LR6 ;;
{% if stride == 2 %} ADD LR8 LR8 LR8 ;;{% endif %}
{% if not packed %}
 SET LR12 LR8 ;;
 {% for b in range(6) %}
 {% if (ix//(2**b))%2 %}ADD LR9 LR9 LR12 ;;{% endif %}
 {% if 2**(b+1)<=ix %}ADD LR12 LR12 LR12 ;;{% endif %}
 {% endfor %}
 {% for i in range(padding) %}SUB LR9 LR9 {{cr.input_dims}}.H ;;{% endfor %}
{% elif stride == 2 %}
 ADD LR9 LR9 LR4 ;;
 {{shift('LR9',(-padding)//2)}}
{% else %}
 SET LR12 LR4 ; SET LR13 CR0 ;;
 INC LR13 2 ;;
packed_y:
 BLT.S LR12 LR13 packed_y_done ;;
 DEC LR12 2 ; INC LR9 1 ; B packed_y ;;
packed_y_done:
 {{shift('LR9',(-padding)//2)}}
 {% if padding%2 %}BZ LR12 packed_y_adjusted ;; INC LR9 1 ;; packed_y_adjusted:{% endif %}
{% endif %}
 {{shift('LR8',-padding)}}
{% for y in range(kh) %}
 BLT.S LR8 CR0 skip_{{y}} ;;
 BGE.S LR8 {{cr.input_dims}}.L skip_{{y}} ;;
 SET LR10 CR0 ;; INC LR10 128 ;;
 {% if packed %}
 LD.MULT.CYCLIC LR9 {{cr.in0}} LR10 ;;
 {% if stride == 1 %}
 SET LR12 CR0 ;; INC.MODP2 LR12 LR8 1 ; BNZ LR12 odd_{{y}} ;;
 {{taps(y,128,true)}}
 B next_{{y}} ;;
odd_{{y}}:
 {{taps(y,192,true)}}
 {% else %}
 {{taps(y,128+64*((y-padding)%2),true)}}
 {% endif %}
 {% else %}
 BGE.S LR5 {{cr.input_dims}}.H empty_{{y}} ;;
 LD.MULT.CYCLIC LR9 {{cr.in0}} LR10 ; B center_{{y}} ;;
empty_{{y}}:
 LD.MULT.CYCLIC LR0 {{cr.weights}} LR10 ;;
center_{{y}}:
 {% if padding %}
 BZ LR5 no_left_{{y}} ;;
 SET LR12 LR9 ;;
 DEC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ; B right_{{y}} ;;
no_left_{{y}}:
 LD.MULT.CYCLIC LR0 {{cr.weights}} LR0 ;;
right_{{y}}:
 {% endif %}
 {% if kw-padding>1 %}
 INC LR10 128 ; SET LR12 LR5 ;;
 INC LR12 1 ;;
 BGE.S LR12 {{cr.input_dims}}.H no_right_{{y}} ;;
 SET LR12 LR9 ;;
 INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.in0}} LR10 ; B loaded_{{y}} ;;
no_right_{{y}}:
 LD.MULT.CYCLIC LR0 {{cr.weights}} LR10 ;;
loaded_{{y}}:
 {% endif %}
 {{taps(y,128,false)}}
 {% endif %}
 B next_{{y}} ;;
skip_{{y}}:
 INC LR7 {{digits}} ;;
next_{{y}}:
 {% if not loop.last %}
 INC LR8 1 {% if not packed %}; ADD LR9 LR9 {{cr.input_dims}}.H{% elif stride == 2 and (y-padding)%2 %}; INC LR9 1{% endif %} ;;
 {% if packed and stride == 1 %}
 SET LR12 CR0 ;; INC.MODP2 LR12 LR8 1 ;;
 BNZ LR12 same_{{y}} ;; INC LR9 1 ;; same_{{y}}:
 {% endif %}
 {% endif %}
{% endfor %}
{% if cin != groups %}
 ADD LR6 LR6 {{cr.input_format}}.H ; ADD LR13 LR3 {{cr.groupstep}} ;;
 ADD LR13 LR13 LR5 ;;
 BLT.S LR6 LR13 input_channel ;;
{% endif %}
 SET LR12 CR1 ; SET LR10 CR1 ; SET LR13 CR0 ; LD.MULT R0 LR12 {{cr.weights}} ;;
 MULT.VE LR0 CR1 7 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR12 1 ; INC LR13 {{samples}} ; LD.MULT R0 LR12 {{cr.weights}} ;;
 MULT.VE LR0 CR1 7 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
{% if short %}
{% for i in range(samples-1) %}
 MULT.VE LR0 CR1 7 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
{% endfor %}
{% else %}
sample:
 MULT.VE LR0 CR1 7 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR13 sample ;;
{% endif %}
 SET LR10 CR1 ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}} ;;
 INC LR10 2 ; SET LR11 CR0 ;;
 DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
 MULT.RC.VE LR0 LR0 7 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
{% if short %}
{% for i in range(samples-2) %}
 MULT.RC.VE LR0 LR0 7 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
{% endfor %}
{% else %}
sum:
 MULT.RC.VE LR0 LR0 7 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR13 sum ;;
{% endif %}
 MULT.RC.VE LR0 LR0 7 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}} ;;
 MULT.VE LR0 CR1 7 LR0 {{ds}} {{q}} ; ACC.ADD ;;
 MULT.VE LR0 CR1 7 LR0 {{ds}} {{q}} ; ACC.SUB ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.weights}} LR0 ;;
 DEC LR12 3 ; LD.MULT R0 LR12 {{cr.weights}} ;;
 MULT.RC.VE LR0 LR0 7 LR0 {{ds}} {{q}} ; ACC.ADD ;;
{% if stride == 1 %}
 SET LR12 LR5 ;;
 INC LR12 1 ;;
 BGE.S LR12 {{cr.output_dims}}.H last_chunk ;;
 INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR5 1 ; B chunk ;;
last_chunk:
 INC LR1 1 ; ACTIVATE.QUANTIZE identity {{tail}} {{oq}} {{cr.out0}} LR1 ;;
{% else %}
 SET LR12 CR0 ;; INC.MODP2 LR12 LR5 1 ;;
 ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.samples}} LR12 ; INC LR5 1 ;;
 BGE.S LR5 {{cr.output_dims}}.H pack_last ;;
 BZ LR12 chunk ;;
 LD.MULT.CYCLIC LR0 {{cr.samples}} LR0 ; SET LR13 CR0 ;;
 MULT.RC.VE LR0 CR1 6 LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR12 {{cr.samples}} LR0 ; INC LR13 2 ;;
 MULT.RC.VE LR0 CR1 6 LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR13 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; B chunk ;;
pack_last:
 LD.MULT.CYCLIC LR0 {{cr.samples}} LR0 ; SET LR13 CR0 ;;
 BZ LR12 pack_single ;;
 MULT.RC.VE LR0 CR1 6 LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR12 {{cr.samples}} LR0 ; INC LR13 2 ;;
pack_single:
 MULT.RC.VE LR0 CR1 6 LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR13 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{tail}} {{oq}} {{cr.out0}} LR1 ;;
{% endif %}
 INC LR4 1 ;; BLT.S LR4 {{cr.output_dims}}.L row ;;
 INC LR14 1 ; SET LR15 CR0 ;;
{% for i in range(0,cout//groups,255) %}INC LR15 {{[255,cout//groups-i]|min}} ;;{% endfor %}
 BLT.S LR14 LR15 same_group ;;
 SET LR14 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ;;
same_group:
 SET LR2 LR7 ;; BLT.S LR2 {{cr.weight_end}} channel ;;
 HALT ;;
