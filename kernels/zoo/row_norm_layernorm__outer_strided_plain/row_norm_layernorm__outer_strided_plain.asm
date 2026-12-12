{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.spatial_ds ~ '.L' %}
{% set k = (channels+127)//128 %}
{% set shift = 0 %}
{% set aligned = shift%16 <= 3 or shift%16 >= 13 %}
{% set group = (in0_d1+127)//128 %}
{% macro imm(r,n) %}
 SET {{r}} CR0 ;;
 {% for b in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**b) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro vec(op='ADD', fmt=q, imm='CR1') %}
 MULT.VE LR0 {{imm}} 0 LR0 {{f}} {{fmt}} ; ACC.{{op}}
{% endmacro %}
{% macro vv(slot,op='ADD',reg='R0') %}
 MULT.RC.VV {{slot}} {{reg}} 0 LR0 {{f}} {{q}} ; ACC.{{op}}
{% endmacro %}
{% macro save(ptr,ds=f,act='identity') %}
 ACTIVATE.QUANTIZE {{act}} {{ds}} {{q}} {{cr.tmp}} {{ptr}}
{% endmacro %}
{% macro split(ptr,n,ds=f) %}
 {{save(ptr,ds)}} ;;
 {% for i in range(n-1) %}
 LD.MULT R0 {{ptr}} {{cr.tmp}} ;;
 {{vec('SUB')}} ; INC {{ptr}} 1 ; {{save(ptr,ds)}} ;;
 {% endfor %}
{% endmacro %}
{# Split grid arithmetic and Newton correction from the spatial-lane seed. #}
{% macro product(a,na,b,nb,dest) %}
 SET LR1 {{a}} ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ; SET LR4 {{b}} ; SET LR8 {{dest}} ;;
 LD.MULT R0 LR4 {{cr.tmp}} ;;
 {% for i in range(na) %}{% for j in range(nb) %}
 {{vv('LR0','ADD.FIRST' if i == 0 and j == 0 else 'ADD','R' ~ j)}}{% if nb == 2 and i == 0 and j == 0 %} ; INC LR4 1 ; LD.MULT R1 LR4 {{cr.tmp}}{% endif %}{% if loop.last and i+1 < na %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0{% endif %}{% if loop.last and i+1 == na %} ; {{save('LR8')}}{% endif %} ;;
 {% endfor %}{% endfor %}
 LD.MULT R0 LR8 {{cr.tmp}} ;;
 {{vec('SUB')}} ; INC LR8 1 ; {{save('LR8')}} ;;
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
 {{vec('SUB',q,cr.half)}} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{vec('SUB',q,cr.half)}} ; {{save('LR5')}} ;;
 LD.MULT R0 LR5 {{cr.tmp}} ; SET LR1 LR5 ;;
 {{vec('SUB')}} ; INC LR1 1 ; {{save('LR1')}} ;;
{% endmacro %}
{% macro average() %}
 SET LR1 CR0 ;;
 {{split('LR1',3,one)}}
 SET LR2 CR0 ;;
 {% for i in range(1 if channels == 2**(channels.bit_length()-1) else 3) %}
 SET LR1 CR0 {% if i %}; INC LR2 1{% endif %}; LD.MULT.CYCLIC LR2 {{cr.crow}} LR0 ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {% for j in range(3) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{f}} {{q}} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{# LR14: input pair base. LR13: parity. LR12: input column. LR15: output row. #}
{% macro begin(tag) %}
 SET LR4 LR14 ; SET LR3 LR11 ; SET LR6 CR0 ;;
 {% if in0_d1//128 or (shift and aligned) %}
 BEQ LR13 LR0 base_{{tag}} ;;
 {% if in0_d1//128 %}INC LR4 {{in0_d1//128}} {% endif %}{% if shift and aligned %}{% if in0_d1//128 %};{% endif %} INC LR3 {{shift}}{% endif %} ;;
 base_{{tag}}:
 {% endif %}
{% endmacro %}
{% macro read_chunk(ds,count,tag,sum=false) %}
 {% if not aligned %}
 BEQ LR13 LR0 direct_{{tag}} ;;
 SET LR2 CR0 ; SET LR1 CR0 ; SET LR5 LR4 ;;
 DEC LR2 1 ; INC LR1 {{shift}} ; LD.MULT R0 LR5 {{cr.in0}} ;;
 {% for n in [([count,128-shift]|min), ([0,count+shift-128]|max)] if n %}
 SET LR8 LR2 ;;
 INC LR8 {{n-1}} ;;
 skew_{{tag}}_{{loop.index}}:
 MULT.EE LR1 CR1 0 LR0 {{f}} {{iq}} ; AGG.SUM{% if not sum %}.FIRST{% endif %} {{'LR0' if sum else 'LR2'}} {{one}} ; INC LR2 1 ; BLT.S LR2 LR8 next_{{tag}}_{{loop.index}} ;;
 {% if not loop.last %}INC LR5 1 ; SET LR1 CR0 ; LD.MULT R0 LR5 {{cr.in0}} ;;{% endif %}
 B end_{{tag}}_{{loop.index}} ;;
 next_{{tag}}_{{loop.index}}:
 INC LR1 1 ; B skew_{{tag}}_{{loop.index}} ;;
 end_{{tag}}_{{loop.index}}:
 {% endfor %}
 B end_{{tag}} ;;
 direct_{{tag}}:
 {% endif %}
 LD.MULT.CYCLIC LR4 {{cr.in0}} LR11 ;;
 {% if aligned and count+shift>128 %}
 BEQ LR13 LR0 loaded_{{tag}} ;;
 SET LR1 LR4 ;; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR9 ;;
 loaded_{{tag}}:
 {% endif %}
 MULT.RC.VE LR3 CR1 0 LR0 {{f}} {{iq}} ; {% if sum %}AGG.SUM LR0 {{ds}}{% else %}ACC.ADD.FIRST{% endif %} ;;
 end_{{tag}}:
{% endmacro %}
{% macro channel_pass(tag,mean=false) %}
 {{begin(tag)}}
 {% if mean %}{{vec('ADD.FIRST',q,'CR0')}} ;;{% else %}
 SET LR7 CR0 ;; INC LR7 32 ;;
 {% if aligned %}
 SET LR1 CR0 ; SET LR10 CR0 ;;
 INC LR1 3 ; INC LR10 128 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
 INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 INC LR1 1 ; LD.MULT R1 LR1 {{cr.tmp}} ;;
 {% endif %}
 {% endif %}
 {% for is_tail in ([false,true] if k>1 else [true]) %}
 {% set ds = tail if is_tail else f %}
 {% set label = tag ~ ('_tail' if is_tail else '_full') %}
 {% if not is_tail %}INC LR6 {{k-2}} ;;{% endif %}
 {{label}}:
 {{read_chunk(ds,(channels-1)%128+1 if is_tail else 128,label,mean)}}
 {% if not mean %}
 {% if aligned %}
 MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ;;
 {{vec('SUB')}} ;;
 MULT.VE LR10 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ; {{save('LR7',ds)}} ;;
 LD.MULT.CYCLIC LR7 {{cr.tmp}} LR11 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR7 1 ; {{save('LR7',ds)}} ;;
 {% else %}
 SET LR1 CR0 ;; INC LR1 3 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {% for i in range(3) %}
 {{vec('SUB')}}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 {{split('LR7',2,ds)}}
 {% endif %}
 INC LR7 1 ;;
 {% endif %}
 {% if not is_tail %}INC LR4 1 ; DEC LR6 1 ; BLT.S LR0 LR6 {{label}} ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro affine(ds) %}
 SET LR2 LR3 ; LD.MULT R0 LR2 {{cr.gamma}} ;;
 {% for i in range(3) %}
 {{vv('LR0','ADD.FIRST' if loop.first else 'ADD')}} ;;
 {{vv('LR11')}}{% if not loop.last %} ; ADD LR2 LR2 {{cr.chunks}} ; LD.MULT R0 LR2 {{cr.gamma}}{% else %} ; SET LR1 CR0{% endif %} ;;
 {% endfor %}
 INC LR1 20 ;;
 {{split('LR1',2)}}
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR9 ;;
 LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{vv('LR9','ADD.FIRST')}} ; INC LR7 1 ; LD.MULT R1 LR7 {{cr.tmp}} ;;
 {{vv('LR9',reg='R1')}} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR9 ;;
 {{vv('LR9',reg='R1')}} ;;
 {{vv('LR9')}} ; SET LR2 LR3 ; LD.MULT R0 LR2 {{cr.beta}} ;;
 {{imm('LR1',32+2*k)}} ADD LR1 LR1 LR15 ;; ADD LR1 LR1 LR15 ;;
 {% for i in range(3) %}
 {{vec()}}{% if not loop.last %} ; ADD LR2 LR2 {{cr.chunks}} ; LD.MULT R0 LR2 {{cr.beta}}{% endif %} ;;
 {% endfor %}
 {{split('LR1',2,ds)}}
 INC LR7 1 ; INC LR15 1 ;;
{% endmacro %}

{% for i in range(5) %}
 {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{i}} CR0 LR6 ;;
{% endfor %}
 SET LR0 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
 SET LR12 CR0 ; SET LR13 CR0 ;;
pixel:
 SET LR11 CR0 ;; INC LR11 128 ;; INC LR11 128 ;;
 SET LR9 LR11 ;; INC LR9 128 ;;
 {{channel_pass('mean',true)}}
 {{average()}}
 SET LR1 CR0 ;; INC LR1 3 ;;
 {{split('LR1',3)}}
 {{channel_pass('center')}}
 SET LR7 CR0 ; SET LR6 CR0 ; {{vec('ADD.FIRST',q,'CR0')}} ;;
 INC LR7 32 ; INC LR6 {{k-1}} ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
variance:
 MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR11 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ;;
 MULT.RC.VS LR11 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ; INC LR7 1 ; BLT.S LR0 LR6 variance_next ;;
 B variance_done ;;
variance_next:
 DEC LR6 1 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ; B variance ;;
variance_done:
 {{average()}}
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR1 CR0 ;;
 INC LR5 12 ; INC LR6 9 ; INC LR1 3 ; LD.MULT R0 LR1 {{cr.crow}} ;;
 {{vec()}} ; {{save('LR5',f,'rsqrt')}} ; SET LR7 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
 INC LR7 14 ; INC LR9 16 ; INC LR10 18 ;;
 SET LR1 LR6 ;;
 {{split('LR1',3)}}
 {{newton(1)}}
 {% for i in range(2) %}
 {{newton(2)}}
 {% endfor %}
 SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR11 ; SET LR9 LR11 ; SET LR3 CR0 ;;
 INC LR9 128 ; SET LR7 CR0 ;; INC LR7 32 ;;
 {% if k>1 %}
affine_full:
 {{affine(f)}}
 INC LR3 1 ;;
 SET LR1 LR3 ;; INC LR1 1 ;; BLT.S LR1 {{cr.chunks}} affine_full ;;
 {% endif %}
 {{affine(tail)}}
 INC LR14 {{group}} ;;
 BLT.S LR15 {{cr.end}} pixel ;;
 {{imm('LR14',32+2*k)}}
 SET LR15 CR0 ; SET LR13 CR0 ; SET LR12 CR0 ;;
 {% if out0_d0 > 1 %}SET LR4 LR14 ;; {{imm('LR5',out0_d0)}}{% endif %}
 {{imm('LR7',2*k)}}
channel:
 SET LR11 CR0 ; SET LR10 LR14 ;;
tile:
 {% set tiles = (out0_d1+127)//128 %}
 {% if out0_d1 % 128 and tiles > 1 %}
 {{imm('LR8',tiles-1)}} BEQ LR11 LR8 tail_count ;;
 {% endif %}
 {% if tiles > 1 %}{{imm('LR8',128)}} B gather ;;{% endif %}
 {% if tiles > 1 %}tail_count:{% endif %}
 {{imm('LR8',(out0_d1-1)%128+1)}}
gather:
 {% for p in [1, 0] %}
 SET LR9 CR0 ; SET LR6 LR10 ;; DEC LR9 1 ; DEC LR8 2 ;;
 {% if p %}INC LR6 {{p}} ;;{% endif %}
 LD.MULT R0 LR6 {{cr.tmp}} ;;
gather_{{p}}:
 MULT.EE LR13 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM.FIRST LR9 {{one}} ; ADD LR6 LR6 LR7 ; INC LR9 1 ; LD.MULT R0 LR6 {{cr.tmp}} ; BLT.S LR9 LR8 gather_{{p}} ;;
 INC LR8 2 ;;
 {% if p == 1 %}
 SET LR1 CR0 ;;
 {% if tiles > 1 and out0_d1 % 128 %}
 {{imm('LR2',128)}} BEQ LR8 LR2 save_full ;;
 {{save('LR1',cr.spatial_ds ~ '.H')}} ;; B save_done ;;
save_full:
 {{save('LR1')}} ;;
save_done:
 {% else %}
 {{save('LR1',cr.spatial_ds ~ '.H' if tiles == 1 else f)}} ;;
 {% endif %}
 {% endif %}
 {% endfor %}
 SET LR1 CR0 ;; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{vec()}} ; SET LR10 LR6 ;;
 {% if out0_d1 % 128 and tiles > 1 %}
 {{imm('LR8',tiles-1)}} BEQ LR11 LR8 store_tail ;;
 {% endif %}
 {% if tiles > 1 %}ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{f}} {{cr.qf_out0}}.L {{cr.out0}} LR15 ;; B stored ;;{% endif %}
store_tail:
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.spatial_ds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR15 ;;
stored:
 INC LR15 1 ; INC LR11 1 ;;
 {{imm('LR8',tiles)}} BLT.S LR11 LR8 tile ;;
 INC LR13 1 ; INC LR12 1 ;;
 {{imm('LR8',128)}} BLT.S LR13 LR8 same_chunk ;;
 SET LR13 CR0 ; INC LR14 2 ;;
same_chunk:
 {{imm('LR8',out0_d2)}} BLT.S LR12 LR8 channel ;;
 {% if out0_d0 > 1 %}
 {{imm('LR8',out0_d1*2*k)}} ADD LR4 LR4 LR8 ; SET LR14 LR4 ; SET LR12 CR0 ;;
 SET LR13 CR0 ; DEC LR5 1 ;; BNE LR5 CR0 channel ;;
 {% endif %}
 HALT ;;
