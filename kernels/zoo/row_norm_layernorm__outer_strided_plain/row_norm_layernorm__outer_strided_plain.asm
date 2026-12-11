{% set q = cr.qf_affine ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set wq = cr.qw ~ '.L' %}
{% set full = cr.dswork ~ '.H' %}
{% set ht = (in0_d2+127)//128 %}
{% set work = cr.dswork ~ ('.L' if ht == 1 else '.H') %}
{% macro at(r,n) %}
 SET {{r}} CR0 ;;
 {% for i in range(n//128) %}INC {{r}} 128 ;;{% endfor %}
 {% if n%128 %}INC {{r}} {{n%128}} ;;{% endif %}
{% endmacro %}
{% macro load(n,base=cr.tmp,bank='R0') %}
 {{at('LR1',n)}} LD.MULT {{bank}} LR1 {{base}} ;;
{% endmacro %}
{% macro vec(op,fmt=q) %}
 MULT.VE LR0 CR1 0 LR0 {{full}} {{fmt}} ; ACC.{{op}} ;;
{% endmacro %}
{% macro rc(slot,op,fmt=q) %}
 MULT.RC.VE {{slot}} CR1 0 LR0 {{full}} {{fmt}} ; ACC.{{op}} ;;
{% endmacro %}
{% macro mac(slot,op='ADD',fmt=q) %}
 MULT.RC.VV {{slot}} R0 0 LR0 {{full}} {{fmt}} ; ACC.{{op}} ;;
{% endmacro %}
{% macro encode(ptr,ds=work,base=cr.tmp,fmt=q) %}
 ACTIVATE.QUANTIZE identity {{ds}} {{fmt}} {{base}} {{ptr}} ;;
 LD.MULT R0 {{ptr}} {{base}} ;;
 {{vec('SUB',fmt)}}
 INC {{ptr}} 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{fmt}} {{base}} {{ptr}} ;;
{% endmacro %}
{% macro split_slots(n,a,b,fmt=q) %}
 {{at('LR1',n)}} {{encode('LR1',fmt=fmt)}}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} {{b}} ;;
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} {{a}} ;;
{% endmacro %}
{% macro average(a,b) %}
 {{split_slots(0,a,b)}}
 {% for i in range(2) %}
 {{load(i,cr.affine)}}
 {% for slot in [a,b] %}
 MULT.RC.VE {{slot}} LR0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro refine() %}
 {{at('LR1',6)}} LD.MULT.CYCLIC LR1 {{cr.tmp}} LR2 ;;
 MULT.RC.VS LR2 0 LR0 {{full}} {{wq}} ; ACC.ADD.FIRST ;;
 {{split_slots(7,'LR3','LR4',wq)}}
 {{load(4,cr.affine)}} {{vec('ADD.FIRST')}}
 {% for i in range(2) %}
 {{load(4+i)}} {{mac('LR3','SUB',wq)}} {{mac('LR4','SUB',wq)}}
 {% endfor %}
 {{at('LR1',7)}} ACTIVATE.QUANTIZE identity {{work}} {{wq}} {{cr.tmp}} LR1 ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;; {{mac('LR2','ADD.FIRST',wq)}}
 ACTIVATE.QUANTIZE identity {{work}} {{wq}} {{cr.tmp}} LR1 ;;
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ;;
 {{load(10)}} {{mac('LR3','ADD.FIRST',wq)}} {{rc('LR2','ADD',wq)}}
{% endmacro %}

{{at('LR0',0)}} {{at('LR2',128)}} {{at('LR3',256)}} {{at('LR4',384)}}
{{at('LR8',channels-1)}} {{at('LR1',0)}}
{% for i in range(5) %}
 {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{i}} {{cr.lut_rsqrt}} LR1 ;;
{% endfor %}
{{load(3,cr.affine)}} {{vec('ADD.FIRST')}}
{{at('LR1',10)}} ACTIVATE.QUANTIZE identity {{full}} {{wq}} {{cr.tmp}} LR1 ;;
SET LR14 CR0 ; SET LR9 CR0 ;;
stripe:
 {# Each lane is one spatial position. Anchor the mean at channel zero. #}
 LD.MULT.CYCLIC LR14 {{cr.in0}} LR2 ; SET LR5 LR14 ; SET LR6 CR0 ;;
 MULT.VE LR0 CR0 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{cr.in0}} ;;
 delta:
 MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; ADD LR5 LR5 LR15 ; INC LR6 1 ;;
 MULT.RC.VE LR2 CR1 0 LR0 {{full}} {{iq}} ; ACC.SUB ; LD.MULT R0 LR5 {{cr.in0}} ; BLT.S LR6 LR8 delta ;;
 {{vec('ADD',iq)}} {{rc('LR2','SUB',iq)}}
 {{average('LR3','LR4')}}
 {{split_slots(2,'LR3','LR4')}}
 SET LR5 LR14 ; SET LR6 CR0 ;; {{at('LR7',16)}}
 center:
 LD.MULT R0 LR5 {{cr.in0}} ;; {{vec('ADD.FIRST',iq)}} {{rc('LR2','SUB',iq)}}
 {{rc('LR3','SUB')}} {{rc('LR4','SUB')}}
 {{encode('LR7',fmt=wq)}}
 INC LR7 1 ; ADD LR5 LR5 LR15 ; INC LR6 1 ;; BGE.S LR8 LR6 center ;;

 {{at('LR7',16)}} SET LR6 CR0 ;;
 MULT.VE LR0 CR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ;;
 variance:
 LD.MULT.CYCLIC LR7 {{cr.tmp}} LR2 ;;
 MULT.RC.VS LR2 0 LR0 {{full}} {{wq}} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{mac('LR2',fmt=wq)}}
 MULT.RC.VV LR2 R0 0 LR0 {{full}} {{wq}} ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR3 ;;
 MULT.RC.VS LR3 0 LR0 {{full}} {{wq}} ; ACC.ADD ; INC LR7 1 ; INC LR6 1 ;; BGE.S LR8 LR6 variance ;;
 {{average('LR3','LR4')}}
 {{load(2,cr.affine)}} {{vec('ADD')}}
 {{at('LR1',4)}} {{encode('LR1',fmt=wq)}}
 DEC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;; {{vec('ADD',wq)}}
 INC LR1 2 ; ACTIVATE.QUANTIZE rsqrt {{work}} {{wq}} {{cr.tmp}} LR1 ;;
 {{at('LR10',2)}}
 refine:
 {{refine()}}
 DEC LR10 1 ;; BEQ LR10 CR0 refined ;;
 {{at('LR1',6)}} ACTIVATE.QUANTIZE identity {{work}} {{wq}} {{cr.tmp}} LR1 ; B refine ;;
 refined:
 {{split_slots(6,'LR2','LR3',wq)}}

 {{at('LR7',16)}} {{at('LR11',6)}} SET LR6 CR0 ; SET LR12 LR9 ;;
 affine:
 LD.MULT R0 LR7 {{cr.tmp}} ; SET LR1 CR0 ;;
 {% for i in range(2) %}
 MULT.RC.VV LR2 R0 0 LR0 {{full}} {{wq}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR7 1 {% if loop.first %}; INC LR1 8{% endif %} ;;
 MULT.RC.VV LR3 R0 0 LR0 {{full}} {{wq}} ; ACC.ADD {% if loop.first %}; LD.MULT R0 LR7 {{cr.tmp}}{% else %}; ACTIVATE.QUANTIZE identity {{work}} {{q}} {{cr.tmp}} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{work}} {{q}} {{cr.tmp}} LR1 ;;
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR4 ;;
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR0 ;;
 LD.MULT R0 LR11 {{cr.affine}} ;;
 {% for i in range(3) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR11 1 ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR11 {{cr.affine}} ;;
 {% endfor %}
 {% for i in range(3) %}
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR11 1 {% if not loop.last %}; LD.MULT R0 LR11 {{cr.affine}}{% else %}; ACTIVATE.QUANTIZE identity {{work}} {{q}} {{cr.reorder}} LR12{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR12 {{cr.reorder}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ; INC LR12 1 ; ACTIVATE.QUANTIZE identity {{work}} {{q}} {{cr.reorder}} LR12 ;;
 DEC LR12 1 ; INC LR6 1 ;; ADD LR12 LR12 {{cr.plane}} ; BGE.S LR8 LR6 affine ;;
 INC LR14 1 ; INC LR9 2 ;; BLT.S LR14 LR15 stripe ;;

{# Patches enumerate flattened spatial positions by their residue modulo the group count. #}
{% set step = out0_d0 if in0_d0 == 1 else 1 %}
{% set tiles = (out0_d1+127)//128 %}
{% set tail = 1+(out0_d1-1)%128 %}
{% set span = in0_d3//step %}
{% set fast = in0_d2 <= 128 and in0_d2 % 8 == 0 and in0_d3 % step == 0 and span in [1,2,4,8,16] and out0_d1 == in0_d2 * span and (tiles == 1 or tail == 128) %}
{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% for i in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n//2**i)%2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro fast_gather(tag,lo) %}
 SET LR5 LR14 ;; {% if lo %}INC LR5 1 ;;{% endif %}
 SET LR6 LR5 ; SET LR7 LR10 ;; INC LR6 {{2*step*span}} ;;
 {% for i in range((128//span).bit_length()-1) %}ADD LR7 LR7 LR7 ;;{% endfor %}
 SET LR2 LR12 ; SET LR3 LR13 ;;
 {% for i in range(span.bit_length()-1) %}ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;{% endfor %}
 {% set blocks = (128 if out0_d1 >= 128 else out0_d1)//span//8 %}
 weave_{{tag}}:
 SET LR0 LR12 ; SET LR1 LR13 ; LD.MULT R0 LR5 {{cr.reorder}} ;;
 ADDB LRD0 LR7 ; INC LR5 {{2*step}} ;;
 {% for b in range(blocks) %}
 MULT.VE LR4 CR1 0 LR4 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 {% if loop.last %}; BLT.S LR5 LR6 weave_next_{{tag}}{% endif %} ;;
 {% if not loop.last %}ADDBI LRD0 8 ; ADDBI LRD2 {{8*span}} ;;{% endif %}
 {% endfor %}
 B weave_end_{{tag}} ;;
 weave_next_{{tag}}:
 ADDBI LRD2 {{1-(blocks-1)*8*span}} ; B weave_{{tag}} ;;
 weave_end_{{tag}}:
 SET LR5 CR0 ;;
{% endmacro %}
{% macro gather(tag,lo) %}
 {% if fast %}{{fast_gather(tag,lo)}}{% else %}
 SET LR5 LR12 ; SET LR6 LR13 ; SET LR7 LR14 ;;
 {{at('LR15',128)}}
 {% if tail != 128 %}
 {{at('LR0',tiles-1)}} BNE LR10 LR0 len_{{tag}} ;; {{at('LR15',tail)}}
 len_{{tag}}:
 {% endif %}
 SET LR2 CR0 ; SET LR3 CR0 ;;
 gather_{{tag}}:
 {% if lo %} INC LR7 1 ;; {% endif %}
 LD.MULT R0 LR7 {{cr.reorder}} ; SET LR0 CR0 ; SET LR1 CR0 ;;
 ADDB LRD0 LR6 ;;
 MULT.VE LR4 CR1 0 LR4 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 7 ;;
 INC LR5 {{step}} ; INC LR7 {{2*ht*step-(1 if lo else 0)}} ; DEC LR15 1 ;;
 {{at('LR0',in0_d3)}} BLT.S LR5 LR0 advance_{{tag}} ;;
 DEC LR5 {{in0_d3}} ; INC LR6 1 ;;
 {{at('LR0',2*ht*in0_d3)}} SUB LR7 LR7 LR0 ;;
 {{at('LR0',128)}} BLT.S LR6 LR0 advance_{{tag}} ;;
 SET LR6 CR0 ; INC LR7 2 ;;
 advance_{{tag}}:
 ADDBI LRD2 1 ; BLT.S CR0 LR15 gather_{{tag}} ;;
 {% endif %}
{% endmacro %}
SET LR4 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
{% if fast %}{{number('LR12',50462976)}} {{number('LR13',117835012)}}{% endif %}
group:
 SET LR11 CR0 ;;
 {% if fast %}{{number('LR15',6+6*channels)}}{% endif %}
 channel:
 SET LR10 CR0 ; SET LR14 LR11 ;;
 {% if not fast %}SET LR13 CR0 ; {% if in0_d0 == 1 %}SET LR12 LR9 ;;{% else %}SET LR12 CR0 ;;{% endif %}{% endif %}
 SET LR0 LR9 ;;
 {% set gstep = 2*ht*(1 if in0_d0 == 1 else in0_d3) %}
 {{at('LR1',gstep)}}
 BEQ LR0 CR0 tile ;;
 group_offset:
 ADD LR14 LR14 LR1 ; DEC LR0 1 ;; BLT.S CR0 LR0 group_offset ;;
 tile:
 {{gather('lo',true)}}
 ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR4 ;;
 {{gather('hi',false)}}
 LD.MULT R0 LR4 {{cr.tmp}} {% if not fast %}; SET LR12 LR5 ; SET LR13 LR6 {% endif %};;
 MULT.VE LR4 CR1 0 LR4 {{full}} {{q}} ; ACC.ADD {% if not fast %}; SET LR14 LR7 {% endif %};;
 {# All-zero NX8 scratch rows decode to tiny nonzero values. Cancel that floor. #}
 {{at('LR0',5)}} LD.MULT R0 LR0 {{cr.affine}} ;;
 MULT.VE LR4 CR1 0 LR4 {{full}} {{q}} ; ACC.ADD ;;
 MULT.VE LR4 CR1 0 LR4 {{full}} {{q}} ; ACC.SUB ;;
 {% if fast %}
 LD.MULT R0 LR15 {{cr.affine}} ;;
 MULT.VE LR4 {{cr.tiny_scale}} 0 LR4 {{full}} {{q}} ; ACC.ADD ;;
 {% endif %}
 {% if tail != 128 %}
 {{at('LR0',tiles-1)}} BEQ LR10 LR0 store_tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 {% if tail != 128 %}
 B stored ;;
 store_tail:
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.dsout}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
 stored:
 {% endif %}
 INC LR8 1 ; INC LR10 1 ;; {{at('LR0',tiles)}} BLT.S LR10 LR0 tile ;;
 {% if fast %}INC LR15 1 ;;{% endif %}
 ADD LR11 LR11 {{cr.plane}} ;; {{number('LR0',2 * channels * ht * in0_d0 * in0_d3)}} BLT.S LR11 LR0 channel ;;
 INC LR9 1 ;; {{at('LR0',out0_d0)}} BLT.S LR9 LR0 group ;;
 HALT ;;
