{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.qf_s0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set nt = (s1_channels + 127) // 128 %}
{% set nk = (s0_k + 127) // 128 %}
{% set pitch = (in0_d2 + 127) // 128 %}
{% macro init(r,n=0) %}
 SET {{r}} CR0 ;;
 {% if n %} INC {{r}} {{n}} ;;{% endif %}
{% endmacro %}
{# Average centered sub-bin samples before quantizing the intermediate row. #}
{% macro gelu() %}
 SET LR1 CR0 ; LD.MULT R0 LR0 {{cr.w}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.w}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.w}} ; SET LR3 CR0 ; ACTIVATE.QUANTIZE generic {{full}} {{q}} {{cr.tmp}} LR3 ;;
 {% for i in range(31) %}
 MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; INC LR3 1 ; ACTIVATE.QUANTIZE generic {{full}} {{q}} {{cr.tmp}} LR3 ;;
 {% endfor %}
 INC LR1 1 ; LD.MULT R0 LR1 {{cr.w}} ; SET LR3 CR0 ;;
 LD.MULT.CYCLIC LR3 {{cr.tmp}} LR0 ;;
 {% for i in range(32) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if not loop.last %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.tmp}} LR0{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro lut(base) %}
 SET LR0 CR0 ;;
 DEC LR0 1 ;;
 {% for i in range(5) %}
 LD.LUT {{i}} {{base}} LR0 ; INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ;;
{% endmacro %}
{% macro vec(op='ADD', fmt=q) %}
 MULT.VE LR0 CR1 0 LR0 {{full}} {{fmt}} ; ACC.{{op}} ;;
{% endmacro %}
{% macro save(n, count) %}
 {{init('LR1',n)}}
 {% for p in range(count) %}
 ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ;;
 {% if not loop.last %}
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ; INC LR1 1 ;;
 {% endif %}
 {% endfor %}
{% endmacro %}
{% macro slots(base,n) %}
 {{init('LR1',base)}}
 {% for slot in ['LR0','LR7','LR4','LR8'][:n] %}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} {{slot}} ;;
 INC LR1 1 ;;
 {% endfor %}
{% endmacro %}
{% macro average() %}
 {{save(0,3)}}
 SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{cr.crow}} LR0 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.crow}} LR7 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.crow}} LR4 ;;
 {% for slot in ['LR0','LR7','LR4'] %}
 {% set first = loop.first %}
 SET LR1 CR0 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {% for j in range(3) %}
 MULT.RC.VE {{slot}} LR0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if first and loop.first %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}

 SET LR12 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
 DEC LR12 1 ;;
 {% for b in range(((s1_rows-1) * pitch).bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD LR13 LR13 LR13 ;;{% endif %}
 {% if (((s1_rows-1) * pitch) // 2**b) % 2 %}INC LR13 1 ;;{% endif %}
 {% endfor %}
row:
 {{lut(cr.lut)}}
 {{init('LR4',3)}}
 SET LR5 CR0 ;;
 {{init('LR6',nt)}}
gemm_tile:
 LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
 {{vec('ADD.FIRST',iq)}}
 {% for i in range(2) %}
 LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
 {{vec('ADD',iq)}}
 {% endfor %}
 SET LR2 LR14 ;;
 DEC LR2 1 ;;
 {{init('LR9',nk)}}
gemm_chunk:
 LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; SET LR3 CR0 ;;
 DEC LR3 1 ;;
 {{init('LR10',126)}}
 {{init('LR7',128)}}
 ADD LR8 LR7 LR7 ;;
 LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR4 {{cr.w}} LR7 ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR4 {{cr.w}} LR8 ; INC LR4 1 ;;
gemm_lane:
 MULT.RC.VE LR0 LR3 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR3 1 ;;
 MULT.RC.VE LR7 LR3 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR7 ; INC LR4 1 ;;
 MULT.RC.VE LR8 LR3 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR8 ; INC LR4 1 ; BLT.S LR3 LR10 gemm_lane ;;
 MULT.RC.VE LR0 LR3 0 LR0 {{full}} {{iq}} ; ACC.ADD ; INC LR3 1 ;;
 MULT.RC.VE LR7 LR3 0 LR0 {{full}} {{iq}} ; ACC.ADD ;;
 MULT.RC.VE LR8 LR3 0 LR0 {{full}} {{iq}} ; ACC.ADD ; DEC LR9 1 ;;
 BNE LR9 CR0 gemm_chunk ;;
 {{gelu()}}
 DEC LR6 1 ;;
 {% if s1_channels % 128 %}
 BEQ LR6 CR0 gemm_tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.s0}} LR5 ;;
 {% if s1_channels % 128 %}
 INC LR5 1 ; B gemm_tile ;;
gemm_tail:
 ACTIVATE.QUANTIZE identity {{tail}} {{q}} {{cr.s0}} LR5 ;;
 {% else %}
 INC LR5 1 ; BNE LR6 CR0 gemm_tile ;;
 {% endif %}

 {{lut(cr.lut_rsqrt)}}
 {{init('LR7',128)}}
 ADD LR4 LR7 LR7 ; SET LR5 CR0 ; LD.MULT R0 LR0 {{cr.s0}} ;;
 ADD LR8 LR4 LR7 ;;
 {% for i in range(nt) %}
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{tail if loop.last else full}}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.s0}}{% endif %} ;;
 {% endfor %}
 {{average()}}
 {{save(6,3)}}
 {{slots(6,3)}}
 SET LR5 CR0 ;;
 {{init('LR9',32)}}
center:
 LD.MULT R0 LR5 {{cr.s0}} ;;
 {{vec('ADD.FIRST')}}
 {% for slot in ['LR0','LR7','LR4'] %}
 MULT.RC.VE {{slot}} CR1 0 LR0 {{full}} {{q}} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{cr.tmp}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR9 ; INC LR5 1 ;;
 INC LR9 1 ;;
 {{init('LR6',nt)}}
 BLT.S LR5 LR6 center ;;

 {{init('LR9',32)}}
 {% for t in range(nt) %}
 {% set ds = tail if loop.last else full %}
 {% set first = loop.first %}
 LD.MULT.CYCLIC LR9 {{cr.tmp}} LR0 ;;
 LD.MULT R0 LR9 {{cr.tmp}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ds}} ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
 {% for p in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{ds}} ;;
 {% endfor %}
 LD.MULT.CYCLIC LR9 {{cr.tmp}} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{ds}} ; INC LR9 1 ;;
 {% endfor %}
 {{average()}}
 {{init('LR1',3)}}
 LD.MULT R0 LR1 {{cr.crow}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{full}} {{q}} {{cr.tmp}} LR0 ;;
 {# One Newton refinement: r + (r / 2) * (1 - variance * r^2). #}
 {{save(9,3)}}
 LD.MULT.CYCLIC LR0 {{cr.tmp}} LR7 ;;
 LD.MULT R0 LR0 {{cr.tmp}} ;;
 MULT.RC.VV LR7 R0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ;;
 {{save(14,2)}}
 {{slots(14,2)}}
 {{init('LR1',9)}}
 {% for i in range(3) %}
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VV LR7 R0 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR1 1 ;;
 {% endfor %}
 {{save(16,2)}}
 {{slots(16,2)}}
 LD.MULT R0 LR0 {{cr.tmp}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; ACC.SUB.FIRST ;;
 MULT.RC.VV LR7 R0 0 LR0 {{full}} {{q}} ; ACC.SUB ;;
 {{vec()}}
 {{save(18,2)}}
 {{slots(18,2)}}
 {{init('LR1',4)}}
 LD.MULT R0 LR1 {{cr.crow}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ;;
 MULT.RC.VV LR7 R0 0 LR0 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR0 {{cr.tmp}} ;;
 {{vec()}}
 {{save(12,2)}}

 {{init('LR9',32)}}
 SET LR11 CR0 ;;
 {{init('LR6',nt-1)}}
normalize:
 LD.MULT.CYCLIC LR9 {{cr.tmp}} LR4 ;;
 LD.MULT.CYCLIC LR9 {{cr.tmp}} LR8 ; INC LR9 1 ;;
 INC LR9 1 ;;
 {# Multiply centered values by the inverse standard deviation. #}
 {{init('LR1',12)}}
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.RC.VV LR4 R0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ;;
 MULT.RC.VV LR8 R0 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.RC.VV LR4 R0 0 LR0 {{full}} {{q}} ; ACC.ADD ;;
 MULT.RC.VV LR8 R0 0 LR0 {{full}} {{q}} ; ACC.ADD ;;
 {{save(20,3)}}
 {{slots(20,3)}}
 SET LR10 LR11 ;;
 {% for i in range(3) %}
 LD.MULT R0 LR10 {{cr.gamma}} ;;
 INC LR10 {{nt}} ;;
 {% for slot in ['LR0','LR7','LR4'] %}
 MULT.RC.VV {{slot}} R0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %} ;;
 {% endfor %}
 {% endfor %}
 SET LR10 LR11 ;;
 {% for i in range(3) %}
 LD.MULT R0 LR10 {{cr.beta}} ;;
 INC LR10 {{nt}} ;;
 {{vec()}}
 {% endfor %}
 BEQ LR11 LR6 norm_tail ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{oq}} {{cr.out0}} LR12 ; INC LR12 1 ; INC LR11 1 ; B normalize ;;
norm_tail:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{tail}} {{oq}} {{cr.out0}} LR12 ; INC LR12 1 ; INC LR14 {{pitch}} ; BLT.S LR14 LR13 row ;;
 HALT ;;
