{% set packed = n <= 64 %}
{% set aligned = n == 64 and (in1_d2-in0_d1*n)%64 == 0 %}
{% set start = in1_d2-in0_d1*n %}
{% set pitch = (in1_d2+127)//128 + (1 if in1_d1 <= 128 else 0) %}
{% set chunks = (k+127)//128 %}
{% set direct = aligned %}
{% macro num(reg, value, tmp='LR15') %}
    SET {{reg}} CR0 ;;
    {% for digit in (value|string) %}
    ADD {{reg}} {{reg}} {{reg}} ;;
    SET {{tmp}} {{reg}} ; ADD {{reg}} {{reg}} {{reg}} ;;
    ADD {{reg}} {{reg}} {{reg}} ;;
    ADD {{reg}} {{reg}} {{tmp}} ;;
    {% if digit != '0' %}INC {{reg}} {{digit}} ;;{% endif %}
    {% endfor %}
{% endmacro %}

{# Keep the seed's head setup, aligning each RHS tile once for reuse by
   all queries. A packed pair uses disjoint lanes in its two variants. #}
{% macro align(tag, right) %}
    SET LR8 LR7 ; SET LR10 LR9 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    {% if right %}
    ADDBI LRD14 {{n}} ;;
    MULT.RC.VE LR12 CR0 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
    {% endif %}
{{tag}}_load:
    LD.MULT R0 LR8 {{cr.in1}} ;;
{{tag}}_move:
    MULT.EE LR10 CR1 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.RESHAPE LRD12 LRD14 7 ;
    DEC LR11 1 ; BEQ LR11 CR1 {{tag}}_store ;;
    INC.MODP2 LR10 CR1 7 ;;
    ADDBI LRD14 1 ; BNE LR10 CR0 {{tag}}_move ;;
    INC LR8 1 ; B {{tag}}_load ;;
{{tag}}_store:
{% endmacro %}

{% if not direct %}
    {{num('LR2',start//128)}}
    SET LR0 CR0 ;;
rhs_group:
    SET LR4 {{cr.in0_d1}} ; SET LR9 CR0 ;;
    {% if start%128 %}INC LR9 {{start%128}} ;;{% endif %}
rhs_head:
    SET LR7 LR2 ; SET LR5 {{cr.k}} ;;
rhs_k:
    {% if aligned %}
    SET LR12 CR0 ; SET LR14 CR1 ; LD.MULT.CYCLIC LR7 {{cr.in1}} LR12 ;;
    INC LR14 1 ;;
    MULT.RC.VE LR9 CR1 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 64 off on LR12 ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.H {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    MULT.RC.VE LR12 CR0 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; INC LR0 1 ;;
    MULT.RC.VE LR9 CR1 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 64 off on LR14 ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    INC LR0 1 ;;
    {% elif packed %}
    SET LR11 CR0 ;;
    INC LR11 {{n}} ;;
    {{align('left',false)}}
    ACTIVATE.QUANTIZE identity {{cr.ds}}.H {{cr.qf_in1}}.L {{cr.rhs}} LR0 ; SET LR11 CR0 ;;
    INC LR0 1 ; INC LR11 {{n}} ;;
    {{align('right',true)}}
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    INC LR0 1 ;;
    {% else %}
    SET LR6 {{cr.tile_ctl}}.L ;;
rhs_tile:
    SET LR11 CR0 ; BEQ LR6 CR1 rhs_tail_width ;;
    INC LR11 128 ; B rhs_align ;;
rhs_tail_width:
    INC LR11 {{(n-1)%128+1}} ;;
rhs_align:
    {{align('wide',false)}}
    BEQ LR6 CR1 rhs_tail_store ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    INC LR0 1 ; INC LR7 1 ; DEC LR6 1 ; B rhs_tile ;;
rhs_tail_store:
    ACTIVATE.QUANTIZE identity {{cr.ds}}.H {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    INC LR0 1 ;;
    {% for i in range((((n+127)//128-1)+127)//128) %}DEC LR7 {{[128,(n+127)//128-1-128*i]|min}} ;;{% endfor %}
    {% endif %}
    ADD LR7 LR7 LR1 ; DEC LR5 1 ; BNE LR5 CR1 rhs_k ;;
    {{num('LR8',n)}}
    ADD LR9 LR9 LR8 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
rhs_normalize:
    BLT.S LR9 LR8 rhs_advance ;;
    DEC LR9 128 ; INC LR2 1 ; B rhs_normalize ;;
rhs_advance:
    DEC LR4 1 ; BNE LR4 CR1 rhs_head ;;
    BEQ LR0 LR3 compute ;;
    {{num('LR8',in1_d1*pitch + start//128 - (in1_d2//128))}}
    ADD LR2 LR2 LR8 ; B rhs_group ;;
{% endif %}

{% macro reduce(tag, pair, half) %}
{{tag}}:
    SET LR7 LR5 ; SET LR8 {{'LR2' if direct else 'LR11'}} ; SET LR9 {{cr.k}} ;;
    {% if pair %}
    SET LR13 LR7 ;;
    {% for i in range((chunks+127)//128) %}INC LR13 {{[128,chunks-128*i]|min}} ;;{% endfor %}
    {% if direct %}SET LR14 LR11 ;; DEC LR14 64 ;;{% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR0 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{{tag}}_chunk:
    SET LR10 CR0 ; LD.MULT R0 LR7 {{cr.in0}} ;;
    {% if pair %}LD.MULT R1 LR13 {{cr.in0}} ;;{% endif %}
    SET LR12 CR0 ; LD.MULT.CYCLIC LR8 {{cr.in1 if direct else cr.rhs}} LR0 ;;
    INC LR12 127 ; DEC LR10 1 ;;
    {% if direct and pair %}INC LR12 128 ;;{% endif %}
{{tag}}_mac:
    MULT.RC.VE {{'LR11' if direct else 'LR0'}} LR10 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD ;
    {% if pair %}
    INC LR10 1 ; {% if not direct %}INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.rhs}} LR0 ;{% endif %} ;;
    MULT.RC.VE {{'LR14' if direct else 'LR0'}} LR10 {{1 if direct else 0}} LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR10 128 ; {% if direct %}ADD LR8 LR8 LR1 ;{% else %}INC LR8 1 ;{% endif %} DEC LR9 1 ; BEQ LR9 CR1 {{tag}}_end ;;
    {% if direct %}
    DEC LR10 128 ; LD.MULT.CYCLIC LR8 {{cr.in1}} LR0 ; BNE LR10 LR12 {{tag}}_mac ;;
    B {{tag}}_next ;;
    {% else %}DEC LR10 128 ;;{% endif %}
    {% else %}
    INC LR10 1 ; ADD LR8 LR8 LR1 ; DEC LR9 1 ; BEQ LR9 CR1 {{tag}}_end ;;
    {% endif %}
    {% if not (direct and pair) %}
    BEQ LR10 LR12 {{tag}}_next ;;
    LD.MULT.CYCLIC LR8 {{cr.in1 if direct else cr.rhs}} LR0 ; B {{tag}}_mac ;;
    {% endif %}
{{tag}}_next:
    INC LR7 1 ; {% if pair %}INC LR13 1 ;{% endif %} B {{tag}}_chunk ;;
{{tag}}_end:
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.ds}}.{{half}} {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
{% endmacro %}

compute:
    {% if direct %}
    SET LR14 LR3 ; SET LR12 CR0 ;;
    MULT.RC.VE LR12 CR0 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in0}}.L {{cr.rhs}} LR14 ;;
    LD.MULT R0 LR14 {{cr.rhs}} ;;
    MULT.EE LR12 {{cr.unit}} 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    SET LR13 CR0 ;;
    {{num('LR2',50462976,'LR7')}}
    {{num('LR3',117835012,'LR7')}}
    MULT.EE LR12 {{cr.mask_byte}} 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD12 LRD2 0 ;;
    MULT.EE LR12 {{cr.mask_byte}} 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD12 LRD2 0 ; ADDBI LRD2 24 ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.tile_ctl}}.H {{cr.rhs}} LR14 ;;
    LD.MASK LR14 {{cr.rhs}} ;;
    {% endif %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;{% if not direct %} SET LR1 {{'CR1' if packed else cr.tile_ctl ~ '.L'}} ;{% endif %} ;;
    {% if packed and not direct %}INC LR1 1 ;;{% endif %}
    {% if direct %}{{num('LR2',start//128)}}{% endif %}
    {{num('LR15',in0_d0,'LR13')}}
group:
    SET LR3 {{cr.in0_d1}} ;;
    {% if direct %}SET LR11 CR0 ;;{% if start%128 %}INC LR11 {{start%128}} ;;{% endif %}{% endif %}
head:
    SET LR4 {{cr.m}} ;;
row:
    {% if not direct %}SET LR11 LR2 ;;{% elif not m%2 %}NOP ;;{% endif %}
    {% if packed %}
    {% if m%2 %}BEQ LR4 CR1 single ;;{% endif %}
    {% if m>1 %}
    {{reduce('pair',true,'L')}}
    ADD LR5 LR13 CR1 ; DEC LR4 2 ; INC LR6 1 ;;
    BNE LR4 CR0 row ;;
    B head_next ;;
    {% endif %}
    {% if m%2 %}
    {{reduce('single',false,'H')}}
    ADD LR5 LR7 CR1 ; INC LR6 1 ;;
    {% endif %}
    {% else %}
    SET LR14 {{cr.tile_ctl}}.L ;;
tile:
    BEQ LR14 CR1 tail ;;
    {{reduce('full',false,'L')}}
    INC LR6 1 ; INC LR11 1 ; DEC LR14 1 ; B tile ;;
    {{reduce('tail',false,'H')}}
    ADD LR5 LR7 CR1 ; INC LR6 1 ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    {% endif %}
head_next:
    {% if direct %}
    SET LR8 CR0 ; INC LR11 64 ;;
    INC LR8 128 ;;
    BNE LR11 LR8 direct_next ;;
    SET LR11 CR0 ; INC LR2 1 ;;
direct_next:
    DEC LR3 1 ; BNE LR3 CR1 head ;;
    {{num('LR8',in1_d1*pitch+start//128-in1_d2//128,'LR13')}}
    ADD LR2 LR2 LR8 ;;
    {% else %}
    {{num('LR8',k*((n+127)//128)*(2 if packed else 1),'LR13')}}
    ADD LR2 LR2 LR8 ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    {% endif %}
    DEC LR15 1 ; BNE LR15 CR1 group ;;
    HALT ;;
