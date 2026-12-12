{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% set w = in0_d3 %}
{% set pack = 1 %}
{% set group = pack*w %}
{% set wc = (group+127)//128 %}
{% set image_rows = (in0_d2+pack-1)//pack*wc %}
{% set spatial = in0_d0*image_rows %}
{% set per = 128//out0_d0 %}
{% set aligned = in0_d0 == 1 and wc == 1 and (image_rows == 1 or (group == 128 and in0_d2 % pack == 0)) and 128 % out0_d0 == 0 and per % 8 == 0 and out0_d1 % 8 == 0 %}
{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% set top = [0,n.bit_length()-7]|max %}
 {% if n %} INC {{r}} {{n // (2**top)}} ;;{% endif %}
 {% for b in range(top-1,-1,-1) %}
 ADD {{r}} {{r}} {{r}} ;;
 {% if (n // (2**b)) % 2 == 1 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro scalar(op='ADD',imm='CR1',fmt=q) %}
 MULT.VE LR0 {{imm}} 0 LR0 {{f}} {{fmt}} ; ACC.{{op}}
{% endmacro %}
{% macro mac(slot,op='ADD',src='R0') %}
 MULT.RC.VV {{slot}} {{src}} 0 LR0 {{f}} {{q}} ; ACC.{{op}}
{% endmacro %}
{% macro save(ptr,base=cr.tmp,act='identity') %}
 ACTIVATE.QUANTIZE {{act}} {{f}} {{q}} {{base}} {{ptr}}
{% endmacro %}
{% macro encode(ptr,pieces,base=cr.tmp) %}
 {{save(ptr,base)}} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ptr}} {{base}} ;;
 {{scalar('SUB')}} {% if base == cr.y %}; ADD {{ptr}} {{ptr}} {{cr.span}}{% else %}; INC {{ptr}} 1{% endif %} ; {{save(ptr,base)}} ;;
 {% endfor %}
{% endmacro %}
{# Preserve the seed kernel's split products and inverse-square-root refinement. #}
{% macro product(a,na,b,nb,dest) %}
 SET LR1 {{a}} ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ; SET LR4 {{b}} ; SET LR8 {{dest}} ;;
 LD.MULT R0 LR4 {{cr.tmp}} ;;
 {% for i in range(na) %}{% for j in range(nb) %}
 {{mac('LR0','ADD.FIRST' if i == 0 and j == 0 else 'ADD','R' ~ j)}}{% if nb == 2 and i == 0 and j == 0 %} ; INC LR4 1 ; LD.MULT R1 LR4 {{cr.tmp}}{% endif %}{% if loop.last and i+1 < na %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0{% endif %}{% if loop.last and i+1 == na %} ; {{save('LR8')}}{% endif %} ;;
 {% endfor %}{% endfor %}
 LD.MULT R0 LR8 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; INC LR8 1 ; {{save('LR8')}} ;;
{% endmacro %}
{% macro newton(n) %}
 {{product('LR5',n,'LR5',n,'LR7')}}
 {{product('LR6',3,'LR7',2,'LR9')}}
 {{product('LR5',n,'LR9',2,'LR10')}}
 SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
 {% for i in range(n) %}
 MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VE LR0 {{cr.half}} 0 LR0 {{f}} {{q}} ; ACC.ADD{% if not loop.last %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0{% else %} ; SET LR1 LR10 ; LD.MULT R0 LR1 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 MULT.VE LR0 {{cr.half}} 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.VE LR0 {{cr.half}} 0 LR0 {{f}} {{q}} ; ACC.SUB ; {{save('LR5')}} ;;
 LD.MULT R0 LR5 {{cr.tmp}} ; SET LR1 LR5 ;;
 {{scalar('SUB')}} ; INC LR1 1 ; {{save('LR1')}} ;;
{% endmacro %}
{% macro average() %}
 SET LR1 CR0 ;;
 {{encode('LR1',3)}}
 {% for i in range(1 if channels == 2**(channels.bit_length()-1) else 3) %}
 SET LR1 CR0 ; SET LR2 CR0 ;;
 {% if i %}INC LR2 {{i}} ;;{% endif %}
 LD.MULT.CYCLIC LR2 {{cr.crow}} LR0 ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {% for j in range(3) %}
 {{mac('LR0','ADD.FIRST' if i == 0 and j == 0 else 'ADD')}}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}

 SET LR0 CR0 ; SET LR14 CR0 ;;
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{i}} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ;;
{{number('LR15',spatial-1)}}
{{number('LR13',spatial)}}
{{number('LR12',channels-1)}}
spatial_row:
SET LR2 LR14 ; SET LR3 CR0 ; LD.MULT R0 LR14 {{cr.in0}} ;;
{{scalar('ADD.FIRST','CR0')}} ;;
channel_sum:
{% if channels > 1 %}
DEC LR12 1 ;;
sum_next:
{{scalar(fmt=iq)}} ; ADD LR2 LR2 LR13 ; INC LR3 1 ; LD.MULT R0 LR2 {{cr.in0}} ; BLT.S LR3 LR12 sum_next ;;
INC LR12 1 ;;
{% endif %}
{{scalar(fmt=iq)}} ;;
{{average()}}
SET LR1 CR0 ;; INC LR1 3 ;;
{{encode('LR1',3)}}
SET LR3 CR0 ; SET LR8 LR14 ; SET LR7 CR0 ;;
INC LR7 32 ;;
{{number('LR11',128)}}
SET LR1 CR0 ;; INC LR1 3 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR11 ;;
INC LR1 1 ; LD.MULT R1 LR1 {{cr.tmp}} ;;
LD.MULT R0 LR8 {{cr.in0}} ;;
center_channel:
{{scalar('ADD.FIRST',fmt=iq)}} ;;
MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ;;
MULT.RC.VE LR11 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ;;
MULT.VE LR11 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ;;
{{encode('LR7',2)}}
INC LR7 1 ; INC LR3 1 ; ADD LR8 LR8 LR13 ;;
BLT.S LR12 LR3 center_done ;;
LD.MULT R0 LR8 {{cr.in0}} ; B center_channel ;;
center_done:
SET LR3 CR0 ; SET LR7 CR0 ; {{scalar('ADD.FIRST','CR0')}} ;;
INC LR7 32 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
variance_channel:
MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR11 ;;
MULT.RC.VS LR11 0 LR0 {{f}} {{q}} ; ACC.ADD ; LD.MULT R0 LR7 {{cr.tmp}} ;;
{{mac('LR0')}} ;;
{{mac('LR0')}} ; INC LR7 1 ; INC LR3 1 ;;
BLT.S LR12 LR3 variance_done ;;
LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ; B variance_channel ;;
variance_done:
{{average()}}
SET LR5 CR0 ; SET LR6 CR0 ; SET LR1 CR0 ;;
INC LR1 3 ; LD.MULT R0 LR1 {{cr.crow}} ;;
{% if image_rows > 1 and ((in0_d2 - 1) % pack + 1)*w % 128 != group % 128 or wc > 1 and group % 128 %}
{{number('LR7',image_rows if pack > 1 else wc)}}
SET LR8 LR14 ; SET LR9 LR7 ;;
DEC LR9 1 ;;
seed_chunk:
BLT.S LR8 LR7 seed_decoded ;;
SUB LR8 LR8 LR7 ; B seed_chunk ;;
seed_decoded:
BEQ LR8 LR9 seed_tail ;;
{{scalar()}} ; INC LR5 12 ; {{save('LR5',cr.tmp,'rsqrt')}} ; B seed_done ;;
seed_tail:
{% endif %}
{{scalar()}} ; INC LR5 12 ; ACTIVATE.QUANTIZE rsqrt {{cr.spatial_ds}}.L {{q}} {{cr.tmp}} LR5 ;;
seed_done:
SET LR7 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
INC LR6 9 ; INC LR7 14 ; INC LR9 16 ;;
INC LR10 18 ; SET LR1 LR6 ;;
{{encode('LR1',3)}}
{{newton(1)}}
SET LR2 CR0 ; SET LR3 CR0 ;;
INC LR3 5 ;;
refine:
{{newton(2)}}
INC LR2 1 ; BLT.S LR2 LR3 refine ;;
SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR11 ;;
SET LR3 CR0 ; SET LR7 CR0 ; SET LR8 LR14 ;;
INC LR7 32 ;;
{{number('LR10',256)}}
{{number('LR4',channels)}}
{{number('LR6',20)}}
LD.MULT R0 LR0 {{cr.gamma}} ;;
affine_channel:
{% for i in range(3) %}
{{mac('LR0','ADD.FIRST' if loop.first else 'ADD')}}{% if loop.first %} ; SET LR2 LR3{% endif %} ;;
{{mac('LR11')}}{% if not loop.last %} ; ADD LR2 LR2 LR4 ; LD.MULT R0 LR2 {{cr.gamma}}{% else %} ; {{save('LR6')}}{% endif %} ;;
{% endfor %}
LD.MULT R0 LR6 {{cr.tmp}} ; SET LR1 LR6 ;;
{{scalar('SUB')}} ; INC LR1 1 ; {{save('LR1')}} ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR10 ;;
LD.MULT R0 LR7 {{cr.tmp}} ;;
{{mac('LR10','ADD.FIRST')}} ; INC LR7 1 ; LD.MULT R1 LR7 {{cr.tmp}} ;;
{{mac('LR10',src='R1')}} ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR10 ;;
{{mac('LR10',src='R1')}} ;;
{{mac('LR10')}} ; SET LR2 LR3 ; LD.MULT R0 LR2 {{cr.beta}} ;;
{% for i in range(3) %}
{{scalar()}}{% if not loop.last %} ; ADD LR2 LR2 LR4 ; LD.MULT R0 LR2 {{cr.beta}}{% else %} ; {{save('LR8',cr.y)}}{% endif %} ;;
{% endfor %}
LD.MULT R0 LR8 {{cr.y}} ; ADD LR1 LR8 {{cr.span}} ;;
{# The final lookahead reaches the first residual weight, still in gamma. #}
{{scalar('SUB')}} ; {{save('LR1',cr.y)}} ; INC LR7 1 ; ADD LR8 LR8 LR13 ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.gamma}} ; BLT.S LR3 LR12 affine_channel ;;
INC LR14 1 ; BLT.S LR14 LR15 spatial_row ;;

{# Channel, patch, token tile: the consumer's physical row order. #}
{% macro gather(count, tag, ds) %}
 {% if aligned %}
 {% for piece in [1,0] %}
 SET LR5 LR2 ;;
 {% if piece %}ADD LR5 LR5 {{cr.span}} ;;{% endif %}
 LD.MULT R0 LR5 {{cr.y}} ;;
 {% for j in range(0,count,8) %}
 MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.RESHAPE LRD6 LRD8 0{% if j %} ; ADDBI LRD8 8{% if j % per %} ; ADDBI LRD6 {{8*out0_d0}}{% else %} ; ADDBI LRD6 {{(8-per)*out0_d0}}{% endif %}{% endif %}{% if not loop.last and (j+8) % per == 0 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.y}}{% endif %} ;;
 {% endfor %}
 {% if (count-8) % per %}ADDBI LRD6 {{ -((count-8)%per)*out0_d0 }} ;;{% endif %}
 {% if count > 8 %}ADDBI LRD8 {{8-count}} ;;{% endif %}
 {% if piece %}{{save('LR0')}} ;;{% else %}
 LD.MULT R0 LR0 {{cr.tmp}} ;;
 {{scalar()}} ; INC LR14 1 ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR14 ;;
 {% endif %}
 {% endfor %}
 {% else %}
 ADD LR8 LR9 LR10 ;;
 {{number('LR6',count)}}
 DEC LR6 1 ;;
 {% for piece in [1,0] %}
 SET LR12 LR8 ; SET LR5 CR0 ;;
 gather_{{tag}}_{{piece}}:
 SET LR1 LR12 ; SET LR2 LR11 ;;
 {% if in0_d0 > 1 %}
 image_{{tag}}_{{piece}}:
 BLT.S LR1 LR15 group_{{tag}}_{{piece}} ;;
 SUB LR1 LR1 LR15 ; ADD LR2 LR2 LR7 ; B image_{{tag}}_{{piece}} ;;
 {% endif %}
 group_{{tag}}_{{piece}}:
 BLT.S LR1 LR4 chunk_{{tag}}_{{piece}} ;;
 SUB LR1 LR1 LR4 ; INC LR2 {{wc}} ; B group_{{tag}}_{{piece}} ;;
 chunk_{{tag}}_{{piece}}:
 {% if wc > 1 %}
 BLT.S LR1 LR3 load_{{tag}}_{{piece}} ;;
 DEC LR1 128 ; INC LR2 1 ; B chunk_{{tag}}_{{piece}} ;;
 load_{{tag}}_{{piece}}:
 {% endif %}
 {% if piece %}ADD LR2 LR2 {{cr.span}} ;;{% endif %}
 LD.MULT R0 LR2 {{cr.y}} ;;
 MULT.EE LR1 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM{% if piece %}.FIRST{% endif %} LR5 {{cr.full}}.H ; ADD LR12 LR12 LR13 ;;
 INC LR5 1 ; BLT.S LR5 LR6 gather_{{tag}}_{{piece}} ;;
 {% endfor %}
 INC LR14 1 ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR14 ;;
 {% endif %}
{% endmacro %}
{% if out0_d0 == 1 and out0_d1 <= 64 and spatial == 1 and channels % 2 == 0 %}
 SET LR11 CR0 ; SET LR14 CR0 ;;
 DEC LR14 1 ;;
 {{number('LR13',channels-1)}}
 {{number('LR6',out0_d1-1)}}
 packed_channel:
 SET LR5 CR0 ;;
 {% for ch in range(2) %}
 SET LR12 CR0 ;;
 packed_token_{{ch}}:
 {% for piece in [1,0] %}
 SET LR2 LR11 ;;
 {% if piece %}ADD LR2 LR2 {{cr.span}} ;;{% endif %}
 LD.MULT R0 LR2 {{cr.y}} ;;
 MULT.EE LR12 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM{% if piece %}.FIRST{% endif %} LR5 {{cr.full}}.H ;;
 {% endfor %}
 INC LR5 1 ; INC LR12 1 ; BLT.S LR12 LR6 packed_token_{{ch}} ;;
 INC LR11 1 ;;
 {% endfor %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.spatial_ds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR14 ; INC LR14 1 ; BLT.S LR11 LR13 packed_channel ;;
{% elif out0_d0 == 1 and channels % 2 == 0 %}
 {# Stream the two channel slots as one packed lane run. #}
 SET LR11 CR0 ; SET LR14 CR0 ;;
 DEC LR14 1 ;;
 {{number('LR13', 128)}}
 {{number('LR15', out0_d1)}}
 {{number('LR4', group)}}
 {{number('LR3', spatial)}}
 packed_pair:
 SET LR12 CR0 ; SET LR5 CR0 ;;
 packed_lane:
 SET LR1 LR12 ; SET LR2 LR11 ;;
 BLT.S LR1 LR15 packed_first ;;
 SUB LR1 LR1 LR15 ; ADD LR2 LR2 LR3 ;;
 packed_first:
 SET LR1 LR1 ;;
 {% if (out0_d1 + group - 1) // group <= 32 %}
 {% for i in range((out0_d1 - 1) // group) %}
 BLT.S LR1 LR4 packed_chunk ;;
 SUB LR1 LR1 LR4 ; INC LR2 {{wc}} ;;
 {% endfor %}
 {% else %}
 packed_group:
 BLT.S LR1 LR4 packed_chunk ;;
 SUB LR1 LR1 LR4 ; INC LR2 {{wc}} ; B packed_group ;;
 {% endif %}
 packed_chunk:
 {% if wc > 1 %}
 packed_chunk_loop:
 BLT.S LR1 LR13 packed_load ;;
 DEC LR1 128 ; INC LR2 1 ; B packed_chunk_loop ;;
 packed_load:
 {% endif %}
 {% for piece in [1,0] %}
 {% if piece %}ADD LR2 LR2 {{cr.span}} ;;{% endif %}
 LD.MULT R0 LR2 {{cr.y}} ;;
 MULT.EE LR1 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM{% if piece %}.FIRST{% endif %} LR5 {{cr.full}}.H ;;
 {% if piece %}SUB LR2 LR2 {{cr.span}} ;;{% endif %}
 {% endfor %}
 INC LR5 1 ; INC LR12 1 ;;
 BLT.S LR5 LR13 packed_no_store ;;
 INC LR14 1 ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{f}} {{cr.qf_out0}}.L {{cr.out0}} LR14 ; SET LR5 CR0 ;;
 packed_no_store:
 {{number('LR6',2*out0_d1)}}
 BLT.S LR12 LR6 packed_lane ;;
 {% if (2*out0_d1) % 128 %}
 INC LR14 1 ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.spatial_ds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR14 ;;
 {% endif %}
 ADD LR11 LR11 LR3 ;;
 ADD LR11 LR11 LR3 ;;
 {{number('LR6',spatial*channels)}}
 BLT.S LR11 LR6 packed_pair ;;
{% elif aligned %}
 {{number('LR6', (1*256+2*65536+3*16777216)*out0_d0)}}
 {{number('LR7', (4+5*256+6*65536+7*16777216)*out0_d0)}}
 {{number('LR8', 1*256+2*65536+3*16777216)}}
 {{number('LR9', 4+5*256+6*65536+7*16777216)}}
 {{number('LR3',spatial)}}
 {{number('LR13',out0_d0)}}
 {{number('LR15',spatial*channels)}}
 {% if out0_d1 >= 128 %}{{number('LR12',(out0_d1//128)*out0_d0)}}{% endif %}
 SET LR11 CR0 ; SET LR14 CR0 ;;
 DEC LR14 1 ;;
 aligned_channel:
 SET LR1 CR0 ;;
 aligned_patch:
 SET LR2 LR11 ; SET LR10 CR0 ;;
 {% if out0_d1 >= 128 %}
 aligned_tile:
 {{gather(128,'full',f)}}
 INC LR2 {{out0_d0}} ; INC LR10 {{out0_d0}} ;;
 BLT.S LR10 LR12 aligned_tile ;;
 {% endif %}
 {% if out0_d1 % 128 %}{{gather(out0_d1 % 128,'tail',cr.spatial_ds ~ '.H')}}{% endif %}
 ADDBI LRD6 1 ; INC LR1 1 ;;
 BLT.S LR1 LR13 aligned_patch ;;
 ADDBI LRD6 {{ -out0_d0 }} ; ADD LR11 LR11 LR3 ;;
 BLT.S LR11 LR15 aligned_channel ;;
{% else %}
 SET LR11 CR0 ; SET LR14 CR0 ;;
 DEC LR14 1 ;;
 output_channel:
 SET LR9 CR0 ;;
 output_patch:
 SET LR10 CR0 ;;
 {{number('LR13',out0_d0)}}
 {{number('LR4',group)}}
 {{number('LR3',128)}}
 {{number('LR15',in0_d2*w)}}
 {% if in0_d0 > 1 %}{{number('LR7',image_rows)}}{% endif %}
 {% if out0_d1 >= 128 %}
 output_full:
 {{gather(128,'full',f)}}
 {{number('LR8',(out0_d1//128)*128*out0_d0)}}
 SUB LR10 LR12 LR9 ;;
 BLT.S LR10 LR8 output_full ;;
 {% endif %}
 {% if out0_d1 % 128 %}
 {{gather(out0_d1 % 128,'tail',cr.spatial_ds ~ '.H')}}
 {% endif %}
 INC LR9 1 ;;
 BLT.S LR9 LR13 output_patch ;;
 {{number('LR1',spatial)}}
 {{number('LR2',spatial*channels)}}
 ADD LR11 LR11 LR1 ;;
 BLT.S LR11 LR2 output_channel ;;
{% endif %}
 HALT ;;
