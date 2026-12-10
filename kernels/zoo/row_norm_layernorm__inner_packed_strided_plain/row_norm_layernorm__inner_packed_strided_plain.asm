{% set q = cr.qf_affine ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.dswork ~ '.H' %}
{% set work = full %}
{% set group_rows = (9*in0_d3+127)//128 %}
{% set final_words = ((in0_d2-1)%9+1)*in0_d3 %}
{% set final_row = group_rows - (final_words+127)//128 + 1 %}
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
{% macro encode(ptr,base=cr.tmp,fmt=q) %}
 ACTIVATE.QUANTIZE identity {{work}} {{fmt}} {{base}} {{ptr}} ;;
 LD.MULT.CYCLIC {{ptr}} {{base}} LR3 ;;
 {{vec('SUB',fmt,slot='LR3')}} ; INC {{ptr}} 1 ; ACTIVATE.QUANTIZE identity {{work}} {{fmt}} {{base}} {{ptr}} ;;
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
{{number('LR8',group_rows)}}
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
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.MAX ; DEC LR10 3 ;;
 {# Zero padding would otherwise contribute rsqrt(eps) to the seed's
    shared quantization scale, swamping the actual inverse deviations. #}
 {% if final_words % 128 and in0_d2 % 9 %}
 {{number('LR6',group_rows+1)}}
 BGE.S LR11 LR6 regular_seed ;;
 {{number('LR6',final_row)}}
 BNE LR8 LR6 regular_seed ;;
 ACTIVATE.QUANTIZE rsqrt {{cr.reorderstep}}.H {{q}} {{cr.tmp}} LR10 ; B seed_ready ;;
 regular_seed:
 {% endif %}
 {% if 9*in0_d3 % 128 %}
 BNE LR8 CR1 full_seed ;;
 ACTIVATE.QUANTIZE rsqrt {{cr.dswork}}.L {{q}} {{cr.tmp}} LR10 ; B seed_ready ;;
 full_seed:
 {% endif %}
 ACTIVATE.QUANTIZE rsqrt {{full}} {{q}} {{cr.tmp}} LR10 ;;
 seed_ready:
 SET LR6 CR1 ;;
 refine_seed:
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
 BEQ LR6 CR0 refined ;;
 INC LR10 2 ; DEC LR6 1 ; ACTIVATE.QUANTIZE identity {{work}} {{q}} {{cr.tmp}} LR10 ; B refine_seed ;;
 refined:
 {{encode('LR10')}}
 DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR1 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR2 ;;

 SET LR6 CR0 ; SET LR9 CR0 ;; INC LR9 16 ;;
 SET LR13 CR0 ;; INC LR13 6 ;;
affine_channel:
 LD.MULT R0 LR9 {{cr.tmp}} ;;
 {% for i in range(2) %}
 {{mac('LR1','ADD.FIRST' if loop.first else 'ADD')}} ; INC LR9 1 ;;
 {{mac('LR2')}} ; {% if loop.last %}LD.MULT R0 LR13 {{cr.affine}} ; SET LR10 CR0{% else %}LD.MULT R0 LR9 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 {{encode('LR10')}}
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;;
 {% for i in range(2) %}
 {{mac('LR3','ADD.FIRST' if loop.first else 'ADD')}} ; INC LR13 1 ;;
 {{mac('LR0')}} ; LD.MULT R0 LR13 {{cr.affine}} ;;
 {% endfor %}
 {% for i in range(2) %}
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR13 1 {% if not loop.last %}; LD.MULT R0 LR13 {{cr.affine}}{% endif %} ;;
 {% endfor %}
 {{encode('LR14',cr.reorder,iq)}}
 INC LR14 1 ; INC LR6 1 ;; BLT.S LR6 LR7 affine_channel ;;
 INC LR4 1 ; DEC LR11 1 ; DEC LR15 1 ;;
 DEC LR8 1 ;;
 BNE LR8 CR0 group_open ;;
 {{number('LR8',group_rows)}}
 group_open:
 BEQ LR15 CR0 reorder_start ;;
 BNE LR11 CR0 spatial ;;
 SET LR11 {{cr.G}} ;;
 {# Skip the rest of this batch's channel planes. #}
 {{number('LR5',(in0_d1-1)*((in0_d2+8)//9)*group_rows)}}
 ADD LR4 LR4 LR5 ; B spatial ;;

{% set width = in0_d3 // out0_d0 %}
{% set block = 8 if width % 8 == 0 else (4 if width % 4 == 0 else 2) %}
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
{% if in0_d0 == 1 and width == 8 and out0_d1 % 128 == 0 and nt <= 2 %}
 SET LR8 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 {{pair(0,0,out0_d0)}}
 SET LR4 LR0 ; SET LR13 LR1 ;;
 {{pair(2,0,1)}}
 SET LR14 LR2 ; SET LR15 LR3 ;;
 {% if nt > 1 %}
 {{number('LR11', ((16//9)*group_rows + ((16%9)*in0_d3)//128)*2*channels)}}
 {% endif %}
 {{number('LR7',out0_d0*channels*nt)}}
packed_batch:
 SET LR6 CR0 ;;
packed_channel:
 {% macro packed_gather(tile, plane) %}
 SET LR9 LR6 ; SET LR0 LR4 ; SET LR1 LR13 ;;
 SET LR2 LR14 ; SET LR3 LR15 ;;
 {% if tile %}
 ADD LR9 LR9 LR11 ;;
 {% endif %}
 {% if plane %}INC LR9 1 ;;{% endif %}
 {% set firstlane = ((tile*16)%9)*in0_d3%128 %}
 {% if firstlane %}ADDBI LRD0 {{firstlane}} ;;{% endif %}
 LD.MULT R0 LR9 {{cr.reorder}} ;;
 {% for i in range(16) %}
 {% set idx = tile*16+i %}
 {% set row = (idx//9)*group_rows + ((idx%9)*in0_d3)//128 %}
 {% set lane = (idx%9)*in0_d3%128 %}
 MULT.VE LR12 CR1 0 LR12 {{full}} {{iq}} ; ACC.RESHAPE LRD0 LRD2 0
 {% if i %}; ADDBI LRD0 {{lane-((idx-1)%9)*in0_d3%128}} ; ADDBI LRD2 8{% endif %}
 {% if not loop.last %}
 {% set next = idx + 1 %}
 {% set nextrow = (next//9)*group_rows + ((next%9)*in0_d3)//128 %}
 {% if nextrow != row %}; ADD LR9 LR9 {{cr.reorderstep}}.L ; LD.MULT R0 LR9 {{cr.reorder}}{% endif %}
 {% endif %} ;;
 {% endfor %}
 {% endmacro %}
 {% for tile in range(nt) %}
 {{packed_gather(tile,1)}}
 ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR12 ;;
 {{packed_gather(tile,0)}}
 LD.MULT R0 LR12 {{cr.tmp}} ;;
 MULT.VE LR12 CR1 0 LR12 {{full}} {{q}} ; ACC.ADD ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.dsout}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 INC LR8 1 ;;
 {% endfor %}
 INC LR6 2 ;; BLT.S LR6 {{cr.reorderstep}}.L packed_channel ;;
 SET LR0 LR4 ; SET LR1 LR13 ;;
 ADDBI LRD0 1 ;;
 SET LR4 LR0 ; SET LR13 LR1 ;;
 BLT.S LR8 LR7 packed_batch ;;
 HALT ;;
{% else %}
 {# Walk output tiles in view order. Decode the logical pixel into the
    stored batch, pack group, physical row, and source lane. #}
 {% set step = out0_d0 if in0_d0 == 1 else 1 %}
 {% set block = block if in0_d0 == 1 else (8 if out0_d1%8 == 0 else (4 if out0_d1%4 == 0 else (2 if out0_d1%2 == 0 else 1))) %}
 SET LR8 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 {{number('LR5',group_rows*2*channels)}}
 batch_lane:
 SET LR6 CR0 ;;
 {{number('LR7',out0_d1*step)}}
 ADD LR7 LR7 LR13 ;;
 channel_out:
 SET LR4 LR13 ;;
 tile:
 {% macro gather(tag,plane) %}
 SET LR14 LR4 ; SET LR11 CR0 ;;
 gather_{{tag}}:
 SET LR9 LR6 ; SET LR10 LR14 ;;
 {% if plane %}INC LR9 1 ;;{% endif %}
 {% if in0_d0 > 1 %}
 {{number('LR0',in0_d2*in0_d3)}}
 {{number('LR1',((in0_d2+8)//9)*group_rows*2*channels)}}
 batch_decode_{{tag}}:
 BLT.S LR10 LR0 group_setup_{{tag}} ;;
 SUB LR10 LR10 LR0 ; ADD LR9 LR9 LR1 ; B batch_decode_{{tag}} ;;
 group_setup_{{tag}}:
 {% endif %}
 {{number('LR0',9*in0_d3)}}
 group_decode_{{tag}}:
 BLT.S LR10 LR0 row_setup_{{tag}} ;;
 SUB LR10 LR10 LR0 ; ADD LR9 LR9 LR5 ; B group_decode_{{tag}} ;;
 row_setup_{{tag}}:
 SET LR15 CR0 ;; INC LR15 128 ;;
 row_decode_{{tag}}:
 BLT.S LR10 LR15 scatter_{{tag}} ;;
 DEC LR10 128 ; ADD LR9 LR9 {{cr.reorderstep}}.L ; B row_decode_{{tag}} ;;
 scatter_{{tag}}:
 LD.MULT R0 LR9 {{cr.reorder}} ;;
 {{pair(0,0,step)}}
 {{pair(2,0,1)}}
 ADDB LRD0 LR10 ; ADDB LRD2 LR11 ;;
 MULT.VE LR12 CR1 0 LR12 {{full}} {{iq}} ; ACC.RESHAPE LRD0 LRD2 {{8-block}} ; INC LR14 {{block*step}} ; INC LR11 {{block}} ;;
 BGE.S LR14 LR7 gathered_{{tag}} ;;
 BLT.S LR11 LR15 gather_{{tag}} ;;
 gathered_{{tag}}:
 {% endmacro %}
 {{gather('lo',1)}}
 {% if out0_d1 % 128 %}
 BLT.S LR14 LR7 full_residual ;;
 ACTIVATE.QUANTIZE identity {{cr.dsout}}.L {{q}} {{cr.tmp}} LR12 ; B residual_ready ;;
 full_residual:
 {% endif %}
 ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR12 ;;
 residual_ready:
 {{gather('hi',0)}}
 LD.MULT R0 LR12 {{cr.tmp}} ;;
 MULT.VE LR12 CR1 0 LR12 {{full}} {{q}} ; ACC.ADD ;;
 {% if out0_d1 % 128 %}
 BLT.S LR14 LR7 full_store ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.dsout}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ; B advance_tile ;;
 full_store:
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.dsout}}.H {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 advance_tile:
 INC LR8 1 ; SET LR4 LR14 ;;
 BLT.S LR14 LR7 tile ;;
 INC LR6 2 ;;
 BLT.S LR6 {{cr.reorderstep}}.L channel_out ;;
 {% if out0_d0 > 1 %}
 {% if in0_d0 == 1 %}INC LR13 1 ;;{% else %}SET LR13 LR7 ;;{% endif %}
 {{number('LR9',out0_d0*channels*nt)}}
 BLT.S LR8 LR9 batch_lane ;;
 {% endif %}
 HALT ;;
{% endif %}
