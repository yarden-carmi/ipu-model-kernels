{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set one = cr.single ~ '.L' %}
{% set k = (s2_channels + 127) // 128 %}
{% set unroll = 12 %}
{% macro ve(op, ds=full, fmt=q, factor='CR1') %}
 MULT.VE LR0 {{factor}} 0 LR0 {{ds}} {{fmt}} ; {{op}}
{% endmacro %}
{% macro store(ptr,ds=full,act='identity') %}
 ACTIVATE.QUANTIZE {{act}} {{ds}} {{q}} {{cr.tmp}} {{ptr}}
{% endmacro %}
{% macro average() %}
 {{store('LR0',one)}} ; SET LR4 CR0 ; SET LR5 CR0 ;;
 INC LR5 3 ; LD.MULT.CYCLIC LR5 {{cr.epsilon}} LR0 ;;
 LD.MULT R0 LR0 {{cr.tmp}} ;;
 {{ve('ACC.SUB',one)}} ; INC LR4 1 ; {{store('LR4',one)}} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{cr.tmp}} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.epsilon}} LR0 ;;
 LD.MULT R0 LR0 {{cr.tmp}} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD ;;
{% endmacro %}
{% macro pair(ds,reduce=false,first=false,prefetch=false,ready=false) %}
 {% if not ready %}LD.MULT R0 LR1 {{cr.in0}} ;;{% endif %}
 {{ve(('AGG.SUM' ~ ('.FIRST' if first else '') ~ ' LR0 ' ~ ds) if reduce else 'ACC.ADD.FIRST',ds,iq,cr.half)}} ; LD.MULT R0 LR2 {{cr.in0}} ;;
 {{ve(('AGG.SUM LR0 ' ~ ds) if reduce else 'ACC.ADD',ds,iq,cr.half)}} ; INC LR1 1 ; INC LR2 1 {% if prefetch %}; LD.MULT R0 LR1 {{cr.in0}}{% endif %} ;;
{% endmacro %}
{% macro center(ds,first) %}
 {{pair(ds)}}
 {% for slot in ['LR3','LR15'] %}
 MULT.RC.VE {{slot}} CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB{% if loop.last %} ; {{store('LR7',ds)}}{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{ve('ACC.SUB',ds)}} ; ADD LR8 LR7 {{cr.K}} ; {{store('LR8',ds)}} ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ds}} {{q}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ds}} ; LD.MULT R0 LR8 {{cr.tmp}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ; LD.MULT.CYCLIC LR8 {{cr.tmp}} LR13 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ;;
 MULT.RC.VS LR13 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ;;
{% endmacro %}
{% macro affine(ds) %}
 LD.MULT R0 LR1 {{cr.gamma}} ; ADD LR2 LR1 {{cr.K}} ;;
 MULT.RC.VV LR3 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{cr.gamma}} ;;
 MULT.RC.VV LR3 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; {{store('LR5',ds)}} ;;
 LD.MULT R0 LR5 {{cr.tmp}} ;;
 {{ve('ACC.SUB',ds)}} ; {{store('LR6',ds)}} ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0 ; ADD LR8 LR7 {{cr.K}} ;;
 LD.MULT R0 LR7 {{cr.tmp}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR13 ;;
 MULT.RC.VV LR13 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR8 {{cr.tmp}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR1 {{cr.beta}} ;;
 {{ve('ACC.ADD',ds)}} ; LD.MULT R0 LR2 {{cr.beta}} ;;
 {{ve('ACC.ADD',ds)}} ; SET LR9 LR1 ; INC LR1 1 ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR9 ;;
{% endmacro %}

{% for i in range(5) %}
 {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{i}} CR0 LR6 ;;
{% endfor %}
 SET LR1 CR0 ; SET LR2 {{cr.K}} ; INC LR13 128 ;;
 INC LR13 128 ; INC LR3 128 ; INC LR15 192 ;;
 INC LR15 192 ;;
{% if k <= unroll %}
 {% for i in range(k) %}{{pair(tail if loop.last else full,true,loop.first,not loop.last,not loop.first)}}{% endfor %}
{% else %}
 ADD LR9 LR2 CR0 ; DEC LR9 1 ;;
 {{pair(full,true,true)}}
sum_chunks:
 {{pair(full,true)}}
 BLT.S LR1 LR9 sum_chunks ;;
 {{pair(tail,true)}}
{% endif %}
 {{average()}}
 INC LR4 1 ; {{store('LR4')}} ;;
 LD.MULT.CYCLIC LR4 {{cr.tmp}} LR3 ;;
 LD.MULT R0 LR4 {{cr.tmp}} ;;
 {{ve('ACC.SUB')}} ; INC LR4 1 ; {{store('LR4')}} ; SET LR1 CR0 ; SET LR2 {{cr.K}} ;;
 LD.MULT.CYCLIC LR4 {{cr.tmp}} LR15 ; SET LR7 CR0 ;;
 INC LR7 8 ;;
 {# Centering uses the vector accumulator, so keep each partial variance in a separate row. #}
{% macro centered_variance(ds) %}
 {{center(ds,true)}}
 ADD LR9 LR8 {{cr.K}} ; {{store('LR9',one)}} ; INC LR7 1 ;;
{% endmacro %}
{% if k <= unroll %}
 {% for i in range(k) %}{{centered_variance(tail if loop.last else full)}}{% endfor %}
{% else %}
 SET LR10 {{cr.K}} ; DEC LR10 1 ;;
center_chunks:
 {{centered_variance(full)}}
 BLT.S LR1 LR10 center_chunks ;;
 {{centered_variance(tail)}}
{% endif %}
 SET LR7 CR0 ;;
 INC LR7 8 ;;
 ADD LR7 LR7 {{cr.K}} ;;
 ADD LR7 LR7 {{cr.K}} ;;
 LD.MULT R0 LR7 {{cr.tmp}} ; ADD LR9 LR7 {{cr.K}} ;;
 {{ve('AGG.SUM.FIRST LR0 ' ~ one,one)}}{% if k > 1 %} ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}} ; DEC LR9 2{% endif %} ;;
{% if k > 1 %}
 {% if k > 2 %}
variance_chunks:
 {{ve('AGG.SUM LR0 ' ~ one,one)}} ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}} ; BLT.S LR7 LR9 variance_chunks ;;
 {% endif %}
 {{ve('AGG.SUM LR0 ' ~ one,one)}} ;;
{% endif %}
 {{average()}}
 LD.MULT R0 LR0 {{cr.epsilon}} ;;
 {{ve('ACC.ADD')}} ; INC LR4 3 ; {{store('LR4',full,'rsqrt')}} ;;
 LD.MULT.CYCLIC LR4 {{cr.tmp}} LR3 ; SET LR1 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 INC LR5 5 ; INC LR6 6 ; SET LR7 CR0 ;;
 INC LR7 8 ;;
{% if k <= unroll %}
 {% for i in range(k) %}{{affine(tail if loop.last else full)}}{% endfor %}
{% else %}
 SET LR10 {{cr.K}} ; DEC LR10 1 ;;
affine_chunks:
 {{affine(full)}}
 BLT.S LR1 LR10 affine_chunks ;;
 {{affine(tail)}}
{% endif %}
 HALT ;;
