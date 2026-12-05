{% set ip = [1, 128 // in0_d3] | max %}
{% set op = [1, 128 // out0_d3] | max %}
{% macro step(r,n) %}{% for i in range(0,n|abs,255) %}{{ 'INC' if n>0 else 'DEC' }} {{r}} {{[255,n|abs-i]|min}} ;;{% endfor %}{% endmacro %}
{% macro tap(p,ky,kx) %}
{% set iy = p * stride + ky - padding %}
{% set lo = [0,(padding-kx+stride-1)//stride]|max %}
{% set hi = [out0_d3-1,(in0_d3-1+padding-kx)//stride]|min %}
{% if lo <= hi %}
    SET LR6 LR4 ; SET LR14 LR3 ; SET LR13 LR5 ;;
    {% if iy %}{{'INC' if iy > 0 else 'DEC'}} LR6 {{iy|abs}} ;{% endif %} {% if iy//ip %}{{'INC' if iy//ip > 0 else 'DEC'}} LR14 {{(iy//ip)|abs}} ;{% endif %} INC LR13 {{2+2*(ky*kw+kx)}} ;;
    BLT.S LR6 CR0 skip_{{p}}_{{ky}}_{{kx}} ;;
    BGE.S LR6 {{cr.height}} skip_{{p}}_{{ky}}_{{kx}} ; LD.MULT R0 LR14 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
    INC LR13 1 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR13 {{cr.weights}} LR7 ; SET LR12 CR0 ;;
    {% set a=(iy%ip)*in0_d3+lo*stride+kx-padding %}{% set b=p*out0_d3+lo %}{% set c=p*out0_d3+hi+1 %}
    {% if a %}{{'INC' if a>0 else 'DEC'}} LR10 {{a|abs}} ;{% endif %} {% if b %}{{'INC' if b>0 else 'DEC'}} LR11 {{b|abs}} ;{% endif %} {% if c %}INC LR12 {{c}} ;{% endif %} ;;
loop_{{p}}_{{ky}}_{{kx}}:
    MULT.RC.VE LR0 LR10 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; AGG.SUM LR11 {{cr.ds}}.H ;;
    MULT.RC.VE LR7 LR10 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; AGG.SUM LR11 {{cr.ds}}.H ;;
    INC LR10 {{stride}} ; INC LR11 1 ;;
    BLT.S LR11 LR12 loop_{{p}}_{{ky}}_{{kx}} ;;
skip_{{p}}_{{ky}}_{{kx}}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR5 CR0 ; SET LR7 CR0 ;; INC LR7 128 ;;
channel:
    SET LR3 LR2 ; SET LR4 CR0 ;;
group:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; SET LR13 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR13 1 ;;
    LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
{% for p in range(op) %}
    SET LR6 LR4 ;; {{step('LR6',p*stride)}}
    BGE.S LR6 {{cr.height}} end_p_{{p}} ;;
    {% for ky in range(kh) %}{% for kx in range(kw) %}{{tap(p,ky,kx)}}{% endfor %}{% endfor %}
    SET LR6 LR4 ;;
end_p_{{p}}:
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.store}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
    {{step('LR3',op*stride//ip)}}
    {{step('LR4',op*stride)}}
    BLT.S LR4 {{cr.height}} group ;;
    {{step('LR2',(in0_d2+ip-1)//ip)}}
    {{step('LR5',2+2*kh*kw)}}
    BLT.S LR5 {{cr.weight_end}} channel ;;
    HALT ;;
