{% set q = cr.qf_affine ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.dswork ~ '.H' %}
{% set work = cr.dswork ~ '.L' %}
{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% for i in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**i) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro vec(op, fmt=q, imm='CR1', slot='LR0') %}
 MULT.RC.VE {{slot}} {{imm}} 0 LR0 {{full}} {{fmt}} ; ACC.{{op}}
{% endmacro %}
{% macro mac(slot,op='ADD') %}
 MULT.RC.VV {{slot}} R0 0 LR0 {{full}} {{q}} ; ACC.{{op}}
{% endmacro %}
{% macro encode(ptr,base=cr.tmp) %}
 ACTIVATE.QUANTIZE identity {{work}} {{q}} {{base}} {{ptr}} ;;
 LD.MULT.CYCLIC {{ptr}} {{base}} LR3 ;;
 {{vec('SUB',slot='LR3')}} ; INC {{ptr}} 1 ; ACTIVATE.QUANTIZE identity {{work}} {{q}} {{base}} {{ptr}} ;;
{% endmacro %}
{% macro average() %}
 SET LR10 CR0 ;;
 {{encode('LR10')}}
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR2 ;;
 SET LR10 CR0 ; LD.MULT R0 LR10 {{cr.affine}} ;;
 {{mac('LR3','ADD.FIRST')}} ;;
 {{mac('LR2')}} ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.affine}} ;;
 {{mac('LR3')}} ;;
 {{mac('LR2')}} ;;
{% endmacro %}
{% macro start_channels() %}
 SET LR5 LR4 ; SET LR6 CR0 ;;
{% endmacro %}
{% macro end_channels(label) %}
 INC LR6 1 ; ADD LR5 LR5 {{cr.G}} ;; BLT.S LR6 LR7 {{label}}
{% endmacro %}

SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
{% for i in range(5) %}
 {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{i}} {{cr.lut_rsqrt}} LR0 ;;
{% endfor %}
SET LR0 CR0 ; INC LR1 128 ; SET LR14 CR0 ;;
ADD LR2 LR1 LR1 ; SET LR11 {{cr.G}} ; SET LR15 {{cr.N}} ;;
ADD LR3 LR2 LR1 ;;
{{number('LR7',channels)}}
spatial:
 {# Subtract the first channel before averaging. Uniform large rows
    then produce exact zeros instead of a cancellation residual. #}
 LD.MULT.CYCLIC LR4 {{cr.in0}} LR1 ;;
 {{start_channels()}}
 {{vec('ADD.FIRST',iq,imm='CR0')}} ; LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ;;
sum_channels:
 {{vec('ADD',iq)}} ; ADD LR5 LR5 {{cr.G}} ;;
 {{vec('SUB',iq,slot='LR1')}} ; INC LR6 1 ;; BLT.S LR6 LR7 sum_next ;;
 B sum_done ;;
sum_next:
 LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ; B sum_channels ;;
sum_done:
 {{average()}}
 SET LR10 CR0 ;; INC LR10 4 ;;
 {{encode('LR10')}}
 DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR2 ;;
 INC LR10 1 ; LD.MULT R1 LR10 {{cr.tmp}} ;;
 {{start_channels()}}
 SET LR9 CR0 ;; INC LR9 16 ; SET LR12 LR1 ;;
center:
 LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ;;
 {{vec('ADD.FIRST',iq)}} ;;
 {{vec('SUB',iq,slot='LR1')}} ;;
 {{vec('SUB',slot='LR2')}} ;;
 MULT.VE LR12 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ;;
 {{encode('LR9')}}
 INC LR9 1 ; {{end_channels('center')}} ;;

 SET LR6 CR0 ; SET LR9 CR0 ;; INC LR9 16 ;;
 {{vec('ADD.FIRST',imm='CR0')}} ;;
variance:
 LD.MULT.CYCLIC LR9 {{cr.tmp}} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
 {{mac('LR0')}} ; LD.MULT.CYCLIC LR9 {{cr.tmp}} LR2 ;;
 {{mac('LR0')}} ;;
 MULT.RC.VS LR2 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR9 1 ; INC LR6 1 ;; BLT.S LR6 LR7 variance ;;
 {{average()}}
 SET LR10 CR0 ;; INC LR10 2 ; LD.MULT R0 LR10 {{cr.affine}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; SET LR10 CR0 ;;
 {# One Newton correction, carrying variance and seed squared as two pieces. #}
 {{encode('LR10')}}
 {{vec('ADD',slot='LR3')}} ;;
 INC LR10 4 ; LD.MULT R0 LR10 {{cr.affine}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.MAX ; DEC LR10 3 ; ACTIVATE.QUANTIZE rsqrt {{work}} {{q}} {{cr.tmp}} LR10 ;;
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR1 ;;
 MULT.RC.VS LR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; INC LR10 1 ;;
 {{encode('LR10')}}
 SET LR10 CR0 ;; INC LR10 4 ; LD.MULT R0 LR10 {{cr.affine}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR2 ;;
 INC LR10 3 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
 {{mac('LR2','SUB')}} ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
 {{mac('LR2','SUB')}} ; SET LR10 CR1 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR2 ;;
 {{mac('LR2','SUB')}} ; INC LR10 2 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
 {{mac('LR2','SUB')}} ; ACTIVATE.QUANTIZE identity {{work}} {{q}} {{cr.tmp}} LR10 ;;
 LD.MULT R0 LR10 {{cr.tmp}} ;;
 {{mac('LR1','ADD.FIRST')}} ; ACTIVATE.QUANTIZE identity {{work}} {{q}} {{cr.tmp}} LR10 ;;
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR2 ;;
 SET LR10 CR0 ;; INC LR10 3 ; LD.MULT R0 LR10 {{cr.affine}} ;;
 {{mac('LR2','ADD.FIRST')}} ; SET LR10 CR0 ;;
 {{vec('ADD',slot='LR1')}} ;;
 {{encode('LR10')}}
 DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR1 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR2 ;;

 SET LR6 CR0 ; SET LR9 CR0 ;; INC LR9 16 ;;
 SET LR13 CR0 ;; INC LR13 6 ;;
affine_channel:
 {% for i in range(2) %}
 LD.MULT R0 LR9 {{cr.tmp}} ;;
 {{mac('LR1','ADD.FIRST' if loop.first else 'ADD')}} ; INC LR9 1 ;;
 {{mac('LR2')}} ;;
 {% endfor %}
 SET LR10 CR0 ;;
 {{encode('LR10')}}
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;;
 {% for i in range(2) %}
 LD.MULT R0 LR13 {{cr.affine}} ;;
 {{mac('LR3','ADD.FIRST' if loop.first else 'ADD')}} ; INC LR13 1 ;;
 {{mac('LR0')}} ;;
 {% endfor %}
 {% for i in range(2) %}
 LD.MULT R0 LR13 {{cr.affine}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR13 1 ;;
 {% endfor %}
 {{encode('LR14',cr.reorder)}}
 INC LR14 1 ; INC LR6 1 ;; BLT.S LR6 LR7 affine_channel ;;
 INC LR4 1 ; DEC LR11 1 ; DEC LR15 1 ;;
 BEQ LR15 CR0 reorder_start ;;
 BNE LR11 CR0 spatial ;;
 SET LR11 {{cr.G}} ;;
 {# Skip the rest of this batch's channel planes. #}
 {{number('LR5',(channels-1)*((in0_d2+1)//2))}}
 ADD LR4 LR4 LR5 ; B spatial ;;

{% set width = in0_d3 // out0_d0 %}
{% set block = 8 if width % 8 == 0 else (4 if width % 4 == 0 else 2) %}
{% set phases = 2 * width // block %}
{% set nt = (out0_d1 + 127) // 128 %}
{% macro pair(pair,start,step) %}
 {% for j in range(2) %}
 SET LR{{pair+j}} CR0 ;;
 {% for i in range(3,-1,-1) %}
 {% if not loop.first %}{% for k in range(8) %}ADD LR{{pair+j}} LR{{pair+j}} LR{{pair+j}} ;;{% endfor %}{% endif %}
 {% if i+4*j >= 8-block and start+(i+4*j-(8-block))*step %}
 INC LR{{pair+j}} {{start+(i+4*j-(8-block))*step}} ;;
 {% endif %}
 {% endfor %}
 {% endfor %}
{% endmacro %}
reorder_start:
 SET LR8 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 {{pair(2,0,1)}}
 SET LR14 LR2 ; SET LR15 LR3 ;;
 {{pair(0,0,out0_d0)}}
 {# LR0:1 hold the source list between channels. Each tile gathers the
    leading and residual planes independently, then performs the final store. #}
 SET LR4 CR0 ;;
batch_lane:
 SET LR6 CR0 ;;
channel_out:
 SET LR5 LR6 ;;
 {{number('LR7',nt)}}
 {{number('LR10',phases)}}
tile:
 SET LR2 LR14 ; SET LR3 LR15 ; SET LR11 LR10 ;;
 SET LR9 LR5 ; SET LR4 LR0 ; SET LR13 LR1 ;;
 {% macro gather(tag,delta) %}
 {% if delta %}INC LR9 1 ;;{% endif %}
 {% if width >= 4 and 128 % (2*width) == 0 and out0_d1 % 128 == 0 %}
 {# Aligned tiles: load one row ahead and reuse it for all its blocks. #}
 LD.MULT R0 LR9 {{cr.reorder}} ;;
 {% for i in range(128 // block) %}
 MULT.VE LR12 CR1 0 LR12 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 {{8-block}}
 {% if i %}; ADDBI LRD2 {{block}}{% endif %}
 {% if i % phases %}; ADDBI LRD0 {{block*out0_d0}}{% elif i %}; SET LR0 LR4 ; SET LR1 LR13{% endif %}
 {% if (i+1) % phases == 0 and i % phases != 0 %}; ADD LR9 LR9 {{cr.reorderstep}}{% if not loop.last %} ; LD.MULT R0 LR9 {{cr.reorder}}{% endif %}{% endif %} ;;
 {% endfor %}
 SET LR0 LR4 ; SET LR1 LR13 ;;
 {% else %}
 {{number('LR10',128 // block)}}
 {% if out0_d1 % 128 %}
 BNE LR7 CR1 gather_{{tag}} ;;
 {{number('LR10',((out0_d1 % 128)+block-1)//block)}}
 {% endif %}
gather_{{tag}}:
 LD.MULT R0 LR9 {{cr.reorder}} ;;
 MULT.VE LR12 CR1 0 LR12 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 {{8-block}} ; DEC LR10 1 ;;
 DEC LR11 1 ; ADDBI LRD0 {{block*out0_d0}} ;;
 BNE LR11 CR0 same_group_{{tag}} ;;
 SET LR11 CR0 ; SET LR0 LR4 ; SET LR1 LR13 ;;
 INC LR11 {{phases}} ;;
 ADD LR9 LR9 {{cr.reorderstep}} ;;
same_group_{{tag}}:
 ADDBI LRD2 {{block}} ; BNE LR10 CR0 gather_{{tag}} ;;
 {% endif %}
 {% endmacro %}
 {# Save the tile's initial phase separately from the next tile state. #}
 SET LR2 LR14 ; SET LR3 LR15 ;;
 {{gather('hi',0)}}
 ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR12 ;;
 {# Recover the initial source phase from the tile index. For widths
    dividing 128 this is always zero. #}
 SET LR0 LR4 ; SET LR1 LR13 ; SET LR9 LR5 ;;
 SET LR2 LR14 ; SET LR3 LR15 ; SET LR11 CR0 ;;
 INC LR11 {{phases}} ;;
 {{gather('lo',1)}}
 LD.MULT R0 LR12 {{cr.tmp}} ;;
 MULT.VE LR12 CR1 0 LR12 {{full}} {{q}} ; ACC.ADD ;;
 {% if out0_d1 % 128 %}
 BNE LR7 CR1 full_store ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.dsout}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ; B advance_tile ;;
full_store:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.dsout}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
advance_tile:
 INC LR8 1 ; DEC LR7 1 ; DEC LR9 1 ;;
 SET LR5 LR9 ; SET LR10 LR11 ; BNE LR7 CR0 tile ;;
 SET LR0 LR4 ; SET LR1 LR13 ; INC LR6 2 ;;
 BLT.S LR6 {{cr.reorderstep}} channel_out ;;
 {% if out0_d0 > 1 %}
 {{number('LR9',out0_d0*channels*nt)}}
 ADDBI LRD0 1 ; BLT.S LR8 LR9 batch_lane ;;
 {% endif %}
 HALT ;;
