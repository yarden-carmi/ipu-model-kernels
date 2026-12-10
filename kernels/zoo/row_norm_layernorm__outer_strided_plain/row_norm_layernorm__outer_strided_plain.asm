{% set q = cr.qf_affine ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.dswork ~ '.H' %}
{% set tail = cr.dswork ~ '.L' %}
{% set chunks = (channels+127)//128 %}
{% macro at(r,n) %}
 SET {{r}} CR0 ;;
 {% for i in range(n//128) %}INC {{r}} 128 ;;{% endfor %}
 {% if n%128 %}INC {{r}} {{n%128}} ;;{% endif %}
{% endmacro %}
{% macro load(n,base=cr.tmp,bank='R0') %}
 {{at('LR1',n)}} LD.MULT {{bank}} LR1 {{base}} ;;
{% endmacro %}
{% macro vec(op,fmt=q,ra='LR0') %}
 MULT.VE {{ra}} CR1 0 LR0 {{full}} {{fmt}} ; ACC.{{op}} ;;
{% endmacro %}
{% macro scalar(op,fmt=q,ra='LR0') %}
 MULT.EE {{ra}} CR1 0 LR0 {{full}} {{fmt}} ; ACC.{{op}} ;;
{% endmacro %}
{% macro mac(slot,op='ADD',bank='R0') %}
 MULT.RC.VV {{slot}} {{bank}} 0 LR0 {{full}} {{q}} ; ACC.{{op}} ;;
{% endmacro %}
{% macro encode(ptr,ds=full,base=cr.tmp) %}
 ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{base}} {{ptr}} ;;
 LD.MULT R0 {{ptr}} {{base}} ;;
 {{vec('SUB')}}
 INC {{ptr}} 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{base}} {{ptr}} ;;
{% endmacro %}
{% macro average() %}
 {# The reduction lives in lane zero. Expand it only after splitting it. #}
 {{at('LR1',0)}} {{encode('LR1')}}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ;;
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR2 ;;
 {% for i in range(2) %}
 {{load(i,cr.affine)}}
 {% for slot in ['LR2','LR3'] %}
 MULT.RC.VE {{slot}} LR0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro refine() %}
 {{at('LR1',6)}} LD.MULT.CYCLIC LR1 {{cr.tmp}} LR2 ;;
 MULT.RC.VS LR2 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ;;
 {{at('LR1',7)}} {{encode('LR1')}}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR4 ;;
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ;;
 {{load(4,cr.affine)}} {{vec('ADD.FIRST')}}
 {% for i in range(2) %}
 {{load(4+i)}} {{mac('LR3','SUB')}} {{mac('LR4','SUB')}}
 {% endfor %}
 {{at('LR1',7)}} ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;; {{mac('LR2','ADD.FIRST')}}
 ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ;;
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ;; {{load(3,cr.affine)}}
 {{mac('LR3','ADD.FIRST')}}
 MULT.RC.VE LR2 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ;;
{% endmacro %}

{{at('LR0',0)}} {{at('LR2',128)}} {{at('LR3',256)}} {{at('LR4',384)}}
{{at('LR1',0)}}
{% for i in range(5) %}
 {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{i}} {{cr.lut_rsqrt}} LR1 ;;
{% endfor %}
SET LR14 CR0 ; SET LR15 CR0 ; SET LR9 CR0 ;;
pixel:
 {# Subtract the first channel before averaging; a large uniform pixel
    then has an exact zero mean difference and centered value. #}
 LD.MULT R1 LR14 {{cr.in0}} ; SET LR5 LR14 ; SET LR6 CR0 ;;
 {{at('LR7',16)}}
delta:
 LD.MULT R0 LR5 {{cr.in0}} ;;
 {{vec('ADD.FIRST',iq)}} {{scalar('SUB',iq,'LR2')}}
 {{encode('LR7')}}
 INC LR7 1 ; INC LR5 1 ; INC LR6 1 ;;
 {{at('LR8',chunks)}} BLT.S LR6 LR8 delta ;;

 {# Mean of the differences, counting only active channels. #}
 {{scalar('ADD.FIRST',q)}}
 {% for j in range(chunks) %}
 {% for i in range(2) %}
 {{load(16+2*j+i)}}
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; AGG.SUM{% if j == 0 and i == 0 %}.FIRST{% endif %} LR0 {{tail if j == chunks-1 else full}} ;;
 {% endfor %}
 {% endfor %}
 {{average()}}
 {{at('LR1',2)}} {{encode('LR1')}}
 LD.MULT R1 LR1 {{cr.tmp}} ;; DEC LR1 1 ;;
 SET LR5 LR14 ; SET LR6 CR0 ;; {{at('LR7',16)}}
center:
 {# Re-read the original input so no quantization of the delta affects affine. #}
 LD.MULT R0 LR5 {{cr.in0}} ;;
 {{vec('ADD.FIRST',iq)}}
 LD.MULT R0 LR14 {{cr.in0}} ;; {{scalar('SUB',iq)}}
 LD.MULT R0 LR1 {{cr.tmp}} ;; {{scalar('SUB')}}
 {{scalar('SUB',q,'LR2')}}
 INC LR6 1 ;; BEQ LR6 LR8 center_tail ;;
 {{encode('LR7')}} INC LR7 1 ; INC LR5 1 ; B center ;;
center_tail:
 {{encode('LR7',tail)}}

 {{at('LR7',16)}} SET LR6 CR0 ;;
 MULT.VE LR0 CR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ;;
variance:
 LD.MULT.CYCLIC LR7 {{cr.tmp}} LR2 ;;
 MULT.RC.VS LR2 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
 {% for i in range(2) %}
 MULT.RC.VV LR2 R0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}}{% if loop.first %} ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR3{% endif %} ;;
 {% endfor %}
 MULT.RC.VS LR3 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ; INC LR7 1 ; INC LR6 1 ;; BLT.S LR6 LR8 variance ;;
 {{average()}}
 {# Broadcast the mean square before using the existing Newton correction. #}
 {{at('LR1',4)}} {{encode('LR1')}}
 LD.MULT R0 LR1 {{cr.tmp}} ;; {{scalar('ADD.FIRST')}}
 DEC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;; {{scalar('ADD')}}
 {{load(2,cr.affine)}} {{vec('ADD')}}
 {{at('LR1',4)}} {{encode('LR1')}}
 DEC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;; {{vec('ADD')}}
 INC LR1 2 ; ACTIVATE.QUANTIZE rsqrt {{full}} {{q}} {{cr.tmp}} LR1 ;;
 {{at('LR10',2)}}
refine:
 {{refine()}}
 DEC LR10 1 ;; BEQ LR10 CR0 refined ;;
 {{at('LR1',6)}} ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ; B refine ;;
refined:
 {{at('LR1',6)}} {{encode('LR1')}}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ;;
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR2 ;;

 {{at('LR7',16)}} {{at('LR11',6)}} SET LR6 CR0 ;;
affine:
 {% for i in range(2) %}
 LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{mac('LR2','ADD.FIRST' if loop.first else 'ADD')}} INC LR7 1 ;;
 {{mac('LR3')}}
 {% endfor %}
 {{at('LR1',8)}} {{encode('LR1')}}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR4 ;;
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
 {% for i in range(3) %}
 LD.MULT R0 LR11 {{cr.affine}} ;;
 {{mac('LR0','ADD.FIRST' if loop.first else 'ADD')}} INC LR11 1 ;;
 {{mac('LR4')}}
 {% endfor %}
 {% for i in range(3) %}
 LD.MULT R0 LR11 {{cr.affine}} ;;
 {{vec('ADD')}} INC LR11 1 ;;
 {% endfor %}
 {{encode('LR9',full,cr.reorder)}}
 INC LR9 1 ; INC LR6 1 ;; BLT.S LR6 LR8 affine ;;
 ADD LR14 LR14 {{cr.inputstep}} ; INC LR15 1 ;; BLT.S LR15 {{cr.N}} pixel ;;

 {# Gather the two quantization pieces across pixels in patches view order. #}
{% set tiles = (out0_d1+127)//128 %}
{% set pixel_step = out0_d0 if in0_d0 == 1 else 1 %}
{% set group_step = 2*chunks*(1 if in0_d0 == 1 else out0_d1) %}
{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% for i in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**i) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro gather(tag,lo) %}
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 LR11 ;;
 {% if lo %}INC LR6 1 ;;{% endif %}
 LD.MULT R0 LR6 {{cr.reorder}} ;;
 BEQ LR10 CR1 last_{{tag}} ;;
 SET LR7 LR10 ;;
 DEC LR7 2 ;;
 MULT.VE LR12 CR1 0 LR12 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR6 {{2*chunks*pixel_step}} ; LD.MULT R0 LR6 {{cr.reorder}} ;;
 BEQ LR7 CR0 advance_{{tag}} ;;
 gather_{{tag}}:
 MULT.VE LR12 CR1 0 LR12 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; INC LR6 {{2*chunks*pixel_step}} ; DEC LR7 1 ; LD.MULT R0 LR6 {{cr.reorder}} ; BLT.S CR1 LR7 gather_{{tag}} ;;
 advance_{{tag}}:
 ADDBI LRD2 1 ;;
 last_{{tag}}:
 MULT.VE LR12 CR1 0 LR12 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR6 {{2*chunks*pixel_step}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
 SET LR5 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
 SET LR13 CR0 ; SET LR15 CR0 ;;
 {{number('LR9',channels)}}
 view_group:
 SET LR4 LR15 ; SET LR5 CR0 ; SET LR0 CR0 ;;
 SET LR1 CR0 ; SET LR13 CR0 ;;
 view_channel:
 SET LR11 LR4 ; SET LR14 CR0 ;;
 view_tile:
 {{at('LR10',128)}}
 {% if out0_d1 % 128 %}
 {{number('LR7',tiles-1)}} BNE LR14 LR7 tile_len_ready ;;
 {{at('LR10',out0_d1%128)}}
 tile_len_ready:
 {% endif %}
 {{gather('lo',true)}}
 {% if out0_d1 % 128 %}
 {{at('LR7',128)}} BEQ LR10 LR7 gather_full_lo ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{cr.dsout}}.L {{q}} {{cr.tmp}} LR12 ; B start_hi ;;
 {% if out0_d1 % 128 %}gather_full_lo:
 ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR12 ;;
 {% endif %}
 start_hi:
 {{gather('hi',false)}}
 LD.MULT R0 LR12 {{cr.tmp}} ;;
 MULT.VE LR12 CR1 0 LR12 {{full}} {{q}} ; ACC.ADD ;;
 {% if out0_d1 % 128 %}
 {{at('LR7',128)}} BEQ LR10 LR7 store_full ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.dsout}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ; B next_tile ;;
 {% if out0_d1 % 128 %}store_full:
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.dsout}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 {% endif %}
 next_tile:
 INC LR8 1 ; INC LR14 1 ; SET LR11 LR6 ;;
 {% if tiles > 1 %}
 {{number('LR7',tiles)}} BLT.S LR14 LR7 view_tile ;;
 {% endif %}
 INC LR5 1 ; INC LR13 1 ; ADDBI LRD0 1 ;;
 {{at('LR7',128)}} BLT.S LR13 LR7 next_channel ;;
 SET LR13 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
 INC LR4 2 ;;
 next_channel:
 BLT.S LR5 LR9 view_channel ;;
 {% if in0_d0 == 1 %}
 ADD LR15 LR15 {{cr.reorderstep}} ;;
 {% else %}
 {{number('LR7',group_step)}} ADD LR15 LR15 LR7 ;;
 {% endif %}
 {{number('LR7',out0_d0*group_step)}} BLT.S LR15 LR7 view_group ;;
 HALT ;;
